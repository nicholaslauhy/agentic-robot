const reviewPageURL = "https://us-central1-agentic-robot-c574c.cloudfunctions.net/requestRegistration/review";

// Edit these strings to customise the registration email.
const wording = {
  subject: "HTX Inspect account request",
  intro: "A new user has requested access to HTX Inspect.",
  name: "Name",
  email: "Email",
  details: "Team or reason for access",
  reviewButton: "Review account request",
  footer: "Open the link on a device with HTX Inspect installed and sign in as an administrator to review the request.",
};

function escapeHTML(value) {
  return value.replace(/[&<>"']/g, (character) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;", "'": "&#39;",
  })[character]);
}

function renderRegistrationEmail({name, email, details}) {
  const link = `${reviewPageURL}#name=${encodeURIComponent(name)}&email=${encodeURIComponent(email)}`;
  const fields = [[wording.name, name], [wording.email, email]];
  if (details) fields.push([wording.details, details]);

  return {
    subject: wording.subject,
    text: [wording.intro, "", ...fields.map(([label, value]) => `${label}: ${value}`), "",
      wording.reviewButton, link, "", wording.footer].join("\n"),
    html: `<p>${escapeHTML(wording.intro)}</p>` +
          `<p>${fields.map(([label, value]) => `<strong>${escapeHTML(label)}:</strong> ${escapeHTML(value)}`).join("<br>")}</p>` +
          `<p><a href="${escapeHTML(link)}">${escapeHTML(wording.reviewButton)}</a></p>` +
          `<p>${escapeHTML(wording.footer)}</p>`,
  };
}

module.exports = {renderRegistrationEmail};
