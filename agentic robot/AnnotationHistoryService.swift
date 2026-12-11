import FirebaseAuth
import Foundation
import ImageIO
import Security
import UIKit

struct AnnotationHistoryEntry: Decodable, Identifiable {
    struct Comparison: Decodable {
        let matched: Int
        let unmatched: Int
        let missed: Int
        let f1: Double?
    }

    let id: UUID
    let reviewerName: String?
    let editedByName: String?
    let editedAt: Date?
    let linkedByName: String?
    let revision: Int
    let canEdit: Bool
    let canLinkReviewer: Bool
    let submittedAt: Date
    let modelVersion: String
    let largeCounts: [String: Int]
    let smallCounts: [String: Int]
    let comparison: Comparison
    let proposals: [DamageTestReview.Box]?
    let largeBoxes: [DamageTestReview.Box]?
    let smallBoxes: [DamageTestReview.Box]?
}

struct AnnotationReviewerOption: Decodable, Identifiable {
    let id: String
    let name: String
}

struct AnnotationHistoryFilter: Equatable {
    var reviewer: String?
    var damage: String?
    var size: String?

    var query: [URLQueryItem] {
        [("reviewer", reviewer), ("damage", damage), ("size", size)].compactMap { name, value in
            value.map { URLQueryItem(name: name, value: $0) }
        }
    }
}

struct AnnotationHistoryPage: Decodable {
    let entries: [AnnotationHistoryEntry]
    let nextCursor: Int?
    let canFilterReviewers: Bool
}

struct AnnotationHistoryRequest {
    let url: URL
    let token: String
    let session: URLSession
}

final class AnnotationHistoryService {
    enum ConnectionError: LocalizedError {
        case signInRequired, restricted, unavailable, missing, conflict, rejected

        var errorDescription: String? {
            switch self {
            case .signInRequired: "Sign in again to access annotation reviews."
            case .restricted: "Your account cannot access annotation reviews."
            case .unavailable: "Could not reach Annotation History. Check the backend connection and try again."
            case .missing: "This review is no longer available."
            case .conflict: "This review has changed. Reload it before making another change."
            case .rejected: "The server could not save the changes. Check the annotation boxes and try again."
            }
        }
    }

    static let shared = AnnotationHistoryService()

    private let session = URLSession(configuration: .ephemeral, delegate: AnnotationHistoryTLS(), delegateQueue: nil)
    private let previewCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 16 * 1024 * 1024
        return cache
    }()

    func request(path: String, query: [URLQueryItem] = []) async throws -> AnnotationHistoryRequest {
        guard let url = Self.endpoint(path: path, query: query) else { throw ConnectionError.unavailable }
        guard let user = Auth.auth().currentUser else { throw ConnectionError.signInRequired }
        let token = try await user.getIDToken()
        guard user.uid == Auth.auth().currentUser?.uid else { throw ConnectionError.signInRequired }
        return AnnotationHistoryRequest(url: url, token: token, session: session)
    }

    func page(before: Int?, filter: AnnotationHistoryFilter) async throws -> AnnotationHistoryPage {
        var query = filter.query
        if let before { query.append(URLQueryItem(name: "before", value: String(before))) }
        return try await decode("damage-test-history", query: query)
    }

    func reviewers() async throws -> [AnnotationReviewerOption] {
        try await decode("damage-test-history/reviewers")
    }

    func detail(_ id: UUID) async throws -> AnnotationHistoryEntry {
        try await decode("damage-test-history/\(id.uuidString)")
    }

    func photo(_ id: UUID) async throws -> UIImage {
        let data = try await fetch("damage-test-history/\(id.uuidString)/photo")
        guard let image = UIImage(data: data) else { throw ConnectionError.unavailable }
        return image
    }

    func photoPreview(_ id: UUID) async throws -> UIImage {
        guard let uid = Auth.auth().currentUser?.uid else { throw ConnectionError.signInRequired }
        let key = "\(uid)/\(id.uuidString)" as NSString
        if let image = previewCache.object(forKey: key) { return image }

        let data = try await fetch("damage-test-history/\(id.uuidString)/photo", query: [URLQueryItem(name: "preview", value: "true")])
        try Task.checkCancellation()
        let image = await Task.detached(priority: .utility) { Self.downsamplePhoto(data) }.value
        try Task.checkCancellation()
        guard Auth.auth().currentUser?.uid == uid else { throw ConnectionError.signInRequired }
        guard let image, let pixels = image.cgImage else { throw ConnectionError.unavailable }
        previewCache.setObject(image, forKey: key, cost: pixels.bytesPerRow * pixels.height)
        return image
    }

    private nonisolated static func downsamplePhoto(_ data: Data) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 640,
        ] as CFDictionary
        guard let preview = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: preview)
    }

    func edit(
        _ id: UUID, revision: Int, large: [DamageTestReview.Box], small: [DamageTestReview.Box]
    ) async throws -> AnnotationHistoryEntry {
        struct Payload: Encodable {
            let revision: Int
            let largeBoxes: [DamageTestReview.Box]
            let smallBoxes: [DamageTestReview.Box]
        }
        return try await decode(
            "damage-test-history/\(id.uuidString)", method: "PATCH",
            body: JSONEncoder().encode(Payload(revision: revision, largeBoxes: large, smallBoxes: small))
        )
    }

    func link(_ id: UUID, reviewerUID: String) async throws -> AnnotationHistoryEntry {
        try await decode(
            "damage-test-history/\(id.uuidString)/reviewer", method: "POST",
            body: JSONEncoder().encode(["uid": reviewerUID])
        )
    }

    func remove(_ id: UUID) async throws {
        _ = try await fetch("damage-test-history/\(id.uuidString)", method: "DELETE")
        if let uid = Auth.auth().currentUser?.uid {
            previewCache.removeObject(forKey: "\(uid)/\(id.uuidString)" as NSString)
        }
    }

    private func decode<T: Decodable>(
        _ path: String, query: [URLQueryItem] = [], method: String = "GET", body: Data? = nil
    ) async throws -> T {
        let data = try await fetch(path, query: query, method: method, body: body)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(T.self, from: data)
    }

    private func fetch(
        _ path: String, query: [URLQueryItem] = [], method: String = "GET", body: Data? = nil
    ) async throws -> Data {
        let authorized = try await request(path: path, query: query)
        var request = URLRequest(url: authorized.url)
        request.httpMethod = method
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        request.setValue("Bearer \(authorized.token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await authorized.session.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200, 204: return data
        case 401: throw ConnectionError.signInRequired
        case 403: throw ConnectionError.restricted
        case 404, 410: throw ConnectionError.missing
        case 409: throw ConnectionError.conflict
        case 422: throw ConnectionError.rejected
        default: throw ConnectionError.unavailable
        }
    }

    private static func endpoint(path: String, query: [URLQueryItem]) -> URL? {
        guard let base = BackendConfiguration.baseURL,
              var url = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return nil }
        if url.scheme?.lowercased() == "http" {
            url.scheme = "https"
            url.port = AnnotationHistoryTLS.localPort
            url.path = ""
        }
        url.path = url.path + "/" + path
        url.queryItems = query.isEmpty ? nil : query
        return url.url
    }
}

private final class AnnotationHistoryTLS: NSObject, URLSessionTaskDelegate {
    static let localPort = 8443

    func urlSession(
        _ session: URLSession, didReceive challenge: URLAuthenticationChallenge
    ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let peer = challenge.protectionSpace
        guard peer.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let base = BackendConfiguration.baseURL, base.scheme?.lowercased() == "http",
              peer.host.lowercased() == base.host?.lowercased(), peer.port == Self.localPort,
              let file = Bundle.main.url(forResource: "AnnotationHistoryLocal", withExtension: "cer") else {
            return (.performDefaultHandling, nil)
        }
        guard let trust = peer.serverTrust,
              let pin = try? Data(contentsOf: file),
              let certificate = SecCertificateCreateWithData(nil, pin as CFData),
              let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first,
              SecCertificateCopyData(leaf) as Data == pin,
              SecTrustSetAnchorCertificates(trust, [certificate] as CFArray) == errSecSuccess,
              SecTrustSetAnchorCertificatesOnly(trust, true) == errSecSuccess,
              SecTrustEvaluateWithError(trust, nil) else {
            return (.cancelAuthenticationChallenge, nil)
        }
        return (.useCredential, URLCredential(trust: trust))
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
