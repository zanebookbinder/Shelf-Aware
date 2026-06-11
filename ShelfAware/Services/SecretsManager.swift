import Foundation

/// Reads API keys from Secrets.plist bundled with the app.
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

    var anthropicAPIKey: String? {
        dict["ANTHROPIC_API_KEY"]
    }

    var googleBooksAPIKey: String? {
        dict["GOOGLE_BOOKS_API_KEY"]
    }
}
