import Foundation

// MARK: - Enriched Result

struct GoogleBooksMetadata {
    let title: String
    let author: String
    let isbn: String?
    let coverImageURL: String?
    let summary: String?
    let genres: [String]
    let averageRating: Double?
    let ratingsCount: Int?
    let pageCount: Int?
    let publishedDate: String?
    let googleBooksID: String?
}

// MARK: - Service

actor GoogleBooksService {

    static let shared = GoogleBooksService()

    private let baseURL = "https://www.googleapis.com/books/v1/volumes"

    // MARK: - Public API

    /// Enrich a list of Claude book results in parallel, updating `onProgress` as each completes.
    func enrichBooks(
        _ books: [ClaudeBookResult],
        onProgress: @Sendable @escaping (Int) -> Void
    ) async throws -> [GoogleBooksMetadata] {

        guard let apiKey = SecretsManager.shared.googleBooksAPIKey else {
            throw AppError.noAPIKey
        }

        var results = [GoogleBooksMetadata](repeating: makeMetadata(from: nil, fallback: books[0]), count: books.count)
        let needsDelay = books.count > 10

        try await withThrowingTaskGroup(of: (Int, GoogleBooksMetadata).self) { group in
            for (index, book) in books.enumerated() {
                group.addTask {
                    if needsDelay && index > 0 {
                        try await Task.sleep(nanoseconds: 50_000_000 * UInt64(index)) // stagger 50ms
                    }
                    let metadata = await self.fetch(book: book, apiKey: apiKey)
                    return (index, metadata)
                }
            }

            var completed = 0
            for try await (index, metadata) in group {
                results[index] = metadata
                completed += 1
                onProgress(completed)
            }
        }

        return results
    }

    // MARK: - Private Helpers

    private func fetch(book: ClaudeBookResult, apiKey: String) async -> GoogleBooksMetadata {
        do {
            return try await fetchFromAPI(book: book, apiKey: apiKey)
        } catch {
            // Fallback: never drop a book
            return makeMetadata(from: nil, fallback: book)
        }
    }

    private func fetchFromAPI(book: ClaudeBookResult, apiKey: String) async throws -> GoogleBooksMetadata {
        // Build the raw query string first, then percent-encode it in one pass.
        // Using URLQueryItem would double-encode the colon in "intitle:" / "inauthor:",
        // turning them into "intitle%3A" which Google Books does not recognise.
        var queryParts = ["intitle:\(book.title)"]
        if let author = book.author, !author.isEmpty {
            queryParts.append("inauthor:\(author)")
        }
        let rawQuery = queryParts.joined(separator: "+")

        // .urlQueryAllowed keeps ":" and "+" un-encoded; spaces become %20.
        guard let encodedQuery = rawQuery.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "\(baseURL)?q=\(encodedQuery)&key=\(apiKey)&maxResults=1") else {
            throw AppError.networkUnavailable
        }

        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw AppError.networkUnavailable
        }

        return try parseGoogleBooksResponse(data, fallback: book)
    }

    private func parseGoogleBooksResponse(_ data: Data, fallback: ClaudeBookResult) throws -> GoogleBooksMetadata {
        struct Response: Decodable {
            let items: [Item]?
            struct Item: Decodable {
                let id: String?
                let volumeInfo: VolumeInfo
            }
            struct VolumeInfo: Decodable {
                let title: String?
                let authors: [String]?
                let description: String?
                let categories: [String]?
                let averageRating: Double?
                let ratingsCount: Int?
                let pageCount: Int?
                let publishedDate: String?
                let imageLinks: ImageLinks?
                let industryIdentifiers: [IndustryIdentifier]?
            }
            struct ImageLinks: Decodable {
                let thumbnail: String?
                let smallThumbnail: String?
            }
            struct IndustryIdentifier: Decodable {
                let type: String
                let identifier: String
            }
        }

        let decoded = try JSONDecoder().decode(Response.self, from: data)
        guard let item = decoded.items?.first else {
            return makeMetadata(from: nil, fallback: fallback)
        }

        let info = item.volumeInfo

        // Prefer ISBN-13, then ISBN-10
        let isbn = info.industryIdentifiers?
            .first(where: { $0.type == "ISBN_13" })?.identifier
            ?? info.industryIdentifiers?
            .first(where: { $0.type == "ISBN_10" })?.identifier

        // Use HTTPS thumbnail; strip edge=curl (causes 403s on some titles);
        // replace zoom=1 with zoom=3 for a larger image.
        let thumbnail = (info.imageLinks?.thumbnail ?? info.imageLinks?.smallThumbnail)?
            .replacingOccurrences(of: "http://", with: "https://")
            .replacingOccurrences(of: "&edge=curl", with: "")
            .replacingOccurrences(of: "zoom=1", with: "zoom=3")

        return GoogleBooksMetadata(
            title:         info.title        ?? fallback.title,
            author:        info.authors?.joined(separator: ", ") ?? fallback.author ?? "",
            isbn:          isbn,
            coverImageURL: thumbnail,
            summary:       info.description,
            genres:        info.categories   ?? [],
            averageRating: info.averageRating,
            ratingsCount:  info.ratingsCount,
            pageCount:     info.pageCount,
            publishedDate: info.publishedDate,
            googleBooksID: item.id
        )
    }

    private func makeMetadata(from _: Void?, fallback book: ClaudeBookResult) -> GoogleBooksMetadata {
        GoogleBooksMetadata(
            title:         book.title,
            author:        book.author ?? "",
            isbn:          nil,
            coverImageURL: nil,
            summary:       nil,
            genres:        [],
            averageRating: nil,
            ratingsCount:  nil,
            pageCount:     nil,
            publishedDate: nil,
            googleBooksID: nil
        )
    }
}
