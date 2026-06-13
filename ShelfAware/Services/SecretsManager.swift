import Foundation

/// Reads configuration from Secrets.plist bundled with the app.
/// All third-party API keys live on the backend now — the app only needs the
/// backend URL and the HMAC app secret used to sign requests.
/// Secrets.plist is listed in .gitignore and must NOT be committed to source control.
struct SecretsManager {
    static let shared = SecretsManager()

    private let dict: [String: String]

    private init() {
        guard
            let url  = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
            let data = try? Data(contentsOf: url),
            let raw  = try? PropertyListSerialization.propertyList(from: data,
                                                                    format: nil) as? [String: String]
        else {
            dict = [:]
            return
        }
        dict = raw
    }

    var backendURL: String? {
        dict["BACKEND_URL"]
    }

    var appSecret: String? {
        dict["APP_SECRET"]
    }
}
