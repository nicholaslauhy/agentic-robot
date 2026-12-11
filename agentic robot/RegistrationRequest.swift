import Foundation

nonisolated struct RegistrationRequest: Hashable {
    private static let scheme = "htx-inspect"
    private static let host = "registration"
    private static let reviewHost = "us-central1-agentic-robot-c574c.cloudfunctions.net"
    private static let reviewPath = "/requestRegistration/review"
    let name: String
    let email: String

    init?(name: String, email: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 120, email.count <= 254,
              name.rangeOfCharacter(from: .controlCharacters) == nil,
              email.range(of: #"\A[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}\z"#,
                          options: .regularExpression) != nil else { return nil }
        self.name = name
        self.email = email
    }

    init?(reviewLink: String) {
        guard var url = URLComponents(string: reviewLink.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        if url.scheme == "https", url.host == Self.reviewHost, url.path == Self.reviewPath {
            guard url.user == nil, url.password == nil, url.port == nil, url.query == nil,
                  let fragment = url.percentEncodedFragment,
                  let appURL = URLComponents(string: "\(Self.scheme)://\(Self.host)/review?\(fragment)") else { return nil }
            url = appURL
        }
        guard url.scheme == Self.scheme, url.host == Self.host, url.path == "/review",
              url.user == nil, url.password == nil, url.port == nil, url.fragment == nil,
              let items = url.queryItems, items.count == 2,
              let name = items.first(where: { $0.name == "name" })?.value,
              let email = items.first(where: { $0.name == "email" })?.value else { return nil }
        self.init(name: name, email: email)
    }
}

nonisolated struct RegistrationEmail {
    private static let endpoint = URL(string: "https://us-central1-agentic-robot-c574c.cloudfunctions.net/requestRegistration")!

    enum DeliveryError: Error { case unavailable, dailyLimit, sending }

    let id = UUID()
    let request: RegistrationRequest
    let details: String

    init(request: RegistrationRequest, details: String) {
        self.request = request
        self.details = details.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func send() async throws {
        var mailRequest = URLRequest(url: Self.endpoint, timeoutInterval: 42)
        mailRequest.httpMethod = "POST"
        mailRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        mailRequest.httpBody = try JSONEncoder().encode([
            "name": request.name, "email": request.email, "details": details, "requestId": id.uuidString,
        ])
        let (data, response) = try await URLSession.shared.data(for: mailRequest)
        let statusCode = (response as? HTTPURLResponse)?.statusCode
        if statusCode == 429 { throw DeliveryError.dailyLimit }
        if statusCode == 409 { throw DeliveryError.sending }
        guard statusCode == 200,
              try JSONDecoder().decode([String: Bool].self, from: data)["success"] == true else {
            throw DeliveryError.unavailable
        }
    }
}
