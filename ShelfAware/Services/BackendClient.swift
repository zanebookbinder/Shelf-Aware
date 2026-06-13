import Foundation
import CryptoKit
import os

/// Signed transport to the ShelfAware backend (AWS Lambda). The backend owns
/// all third-party API keys; the app authenticates each request with a
/// per-install device UUID and an HMAC app secret (see backend/README.md):
///   signature = hex(HMAC-SHA256(secret, "{timestamp}.{path}.{sha256hex(body)}"))
struct BackendClient {

    static let shared = BackendClient()

    static let logger = Logger(subsystem: "com.zanebookbinder.shelfaware", category: "backend")

    private static let deviceIDKey = "shelfaware.device.id"

    /// Stable per-install identifier; the backend rate-limits per device.
    static var deviceID: String {
        if let existing = UserDefaults.standard.string(forKey: deviceIDKey) {
            return existing
        }
        let id = UUID().uuidString.lowercased()
        UserDefaults.standard.set(id, forKey: deviceIDKey)
        return id
    }

    func get(_ path: String, query: [URLQueryItem]) async throws -> Data {
        try await send(request(path: path, query: query, body: nil))
    }

    func post(_ path: String, body: Data, timeout: TimeInterval = 120) async throws -> Data {
        try await send(request(path: path, query: nil, body: body, timeout: timeout))
    }

    // MARK: - Internals

    private func request(
        path: String,
        query: [URLQueryItem]?,
        body: Data?,
        timeout: TimeInterval = 30
    ) throws -> URLRequest {
        guard
            let base = SecretsManager.shared.backendURL,
            var components = URLComponents(string: base),
            let secret = SecretsManager.shared.appSecret
        else {
            throw AppError.noAPIKey
        }
        components.path = path
        components.queryItems = query
        guard let url = components.url else { throw AppError.networkUnavailable }

        // The signed path must match the backend's rawPath (no query string).
        let timestamp = String(Int(Date().timeIntervalSince1970))
        let bodyHash = SHA256.hash(data: body ?? Data()).hexString
        let key = SymmetricKey(data: Data(secret.utf8))
        let signature = HMAC<SHA256>.authenticationCode(
            for: Data("\(timestamp).\(path).\(bodyHash)".utf8),
            using: key
        )

        var request = URLRequest(url: url)
        request.httpMethod = body == nil ? "GET" : "POST"
        request.httpBody = body
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(Self.deviceID, forHTTPHeaderField: "x-sa-device")
        request.setValue(timestamp, forHTTPHeaderField: "x-sa-timestamp")
        request.setValue(signature.hexString, forHTTPHeaderField: "x-sa-signature")
        return request
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let method = request.httpMethod ?? "GET"
        let path = request.url?.path ?? "?"
        let started = Date()
        Self.logger.info("→ \(method, privacy: .public) \(path, privacy: .public) (\(request.httpBody?.count ?? 0) bytes)")

        let (data, response) = try await URLSession.shared.data(for: request)
        let elapsed = String(format: "%.1fs", Date().timeIntervalSince(started))
        guard let http = response as? HTTPURLResponse else {
            Self.logger.error("← \(method, privacy: .public) \(path, privacy: .public) invalid response after \(elapsed, privacy: .public)")
            throw AppError.visionFailed("Invalid HTTP response")
        }
        guard (200...299).contains(http.statusCode) else {
            let message = (try? JSONDecoder().decode([String: String].self, from: data))?["error"]
                ?? (String(data: data, encoding: .utf8) ?? "unknown error")
            Self.logger.error("← \(method, privacy: .public) \(path, privacy: .public) HTTP \(http.statusCode) after \(elapsed, privacy: .public): \(message, privacy: .public)")
            throw AppError.visionFailed("HTTP \(http.statusCode): \(message)")
        }
        Self.logger.info("← \(method, privacy: .public) \(path, privacy: .public) 200 in \(elapsed, privacy: .public) (\(data.count) bytes)")
        return data
    }
}

private extension Sequence where Element == UInt8 {
    var hexString: String { map { String(format: "%02x", $0) }.joined() }
}
