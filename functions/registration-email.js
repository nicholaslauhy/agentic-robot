const {createHash, createHmac} = require("node:crypto");
const {readFileSync} = require("node:fs");
const {join} = require("node:path");
const nodemailer = require("nodemailer");
const {renderRegistrationEmail} = require("./registration-email-template");

const reviewPage = readFileSync(join(__dirname, "registration-review.html"), "utf8");
const reviewScript = createHash("sha256").update(reviewPage.match(/<script>([\s\S]*?)<\/script>/)[1]).digest("base64");
const attemptsPerDay = 25;
const sendLeaseMilliseconds = 60 * 1000;
const dayMilliseconds = 24 * 60 * 60 * 1000;
const emailPattern = /^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$/;

function registrationPayload(body) {
  const {name, email, details, requestId} = body ?? {};
  if (![name, email, details, requestId].every((value) => typeof value === "string")) {
    return null;
  }
  const cleaned = {name: name.trim(), email: email.trim(), details: details.trim(), requestId};
  if (!cleaned.name || Array.from(cleaned.name).length > 120 || /\p{Cc}/u.test(cleaned.name) ||
      cleaned.email.length > 254 || !emailPattern.test(cleaned.email) ||
      Array.from(cleaned.details).length > 500 ||
      !/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(requestId)) {
    return null;
  }
  return cleaned;
}

function sendRegistrationEmail(smtp, request) {
  const transport = nodemailer.createTransport({
    host: "smtp-relay.brevo.com",
    port: 587,
    secure: false,
    requireTLS: true,
    auth: {user: smtp.login, pass: smtp.key},
    connectionTimeout: 8_000,
    greetingTimeout: 8_000,
    socketTimeout: 12_000,
  });
  return transport.sendMail({
    from: {name: "HTX Inspect", address: smtp.sender},
    to: smtp.recipient,
    messageId: `<${request.requestId}@agentic-robot-c574c.firebaseapp.com>`,
    ...renderRegistrationEmail(request),
  });
}

function createRegistrationHandler({db, smtpConfig, send = sendRegistrationEmail, clock = Date.now}) {
  return async (request, response) => {
    response.set("Cache-Control", "no-store");
    if (request.method === "GET" && request.path === "/review") {
      response.set("Referrer-Policy", "no-referrer")
          .set("Content-Security-Policy", `default-src 'none'; style-src 'unsafe-inline'; script-src 'sha256-${reviewScript}'; base-uri 'none'; frame-ancestors 'none'`)
          .type("html").send(reviewPage);
      return;
    }
    if (request.method !== "POST") {
      response.set("Allow", "POST").status(405).end();
      return;
    }
    const payload = registrationPayload(request.body);
    if (!payload) {
      response.status(400).json({error: "Enter your full name and a valid email address."});
      return;
    }

    const smtp = smtpConfig();
    if (!smtp.key || !smtp.login || !smtp.sender || !smtp.recipient) {
      response.status(503).json({error: "Automatic email is unavailable."});
      return;
    }

    const now = clock();
    const day = Math.floor(now / dayMilliseconds);
    const emailKey = createHmac("sha256", smtp.key).update(payload.email.toLowerCase()).digest("hex");
    const requestKey = `${emailKey}_${payload.requestId.toLowerCase()}`;
    const firestore = db();
    const limit = firestore.collection("_registration_email").doc("quota");

    async function finishReservation(sent) {
      await firestore.runTransaction(async (transaction) => {
        const quota = (await transaction.get(limit)).data();
        const requestState = quota?.requests?.[requestKey];
        if (quota?.day !== day || requestState?.startedAt !== now) return;
        if (sent) {
          requestState.sent = true;
        } else {
          delete quota.requests[requestKey];
        }
        transaction.set(limit, quota);
      });
    }

    try {
      const reservation = await firestore.runTransaction(async (transaction) => {
        const current = (await transaction.get(limit)).data();
        const quota = current?.day === day ? current : {day, attempts: 0, requests: {}};
        quota.requests ??= {};
        const prior = quota.requests[requestKey];
        // Keep successful receipts from the previous quota format during rollout.
        const legacy = quota.emails?.[emailKey];
        if (prior?.sent || (legacy?.sent && legacy.id === payload.requestId)) return "sent";
        if (prior && now - prior.startedAt < sendLeaseMilliseconds) return "sending";
        if (quota.attempts >= attemptsPerDay) return "limited";
        quota.attempts += 1;
        quota.requests[requestKey] = {startedAt: now, sent: false};
        transaction.set(limit, quota);
        return "reserved";
      });

      if (reservation === "limited") {
        response.status(429).json({error: "The daily account request limit has been reached."});
        return;
      }
      if (reservation === "sending") {
        response.status(409).json({error: "This request is already being sent."});
        return;
      }
      if (reservation === "reserved") {
        try {
          await send(smtp, payload);
        } catch (error) {
          await finishReservation(false);
          throw error;
        }
        await finishReservation(true);
      }
      response.status(200).json({success: true});
    } catch (error) {
      console.warn("Registration email could not be confirmed", {code: error.code});
      response.status(503).json({error: "Automatic email could not be confirmed."});
    }
  };
}

module.exports = {createRegistrationHandler};
