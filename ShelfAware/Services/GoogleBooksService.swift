import Foundation
import UIKit

// MARK: - Enriched Result

struct GoogleBooksMetadata {
    let title: String
    let author: String
    let isbn: String?
    var coverImageURL: String?
    let summary: String?
    let genres: [String]
    let averageRating: Double?
    let ratingsCount: Int?
    let pageCount: Int?
    let publishedDate: String?
    let googleBooksID: String?
    // Defaults keep the memberwise init unchanged for non-Hardcover sources.
    var hardcoverSlug: String? = nil
    var moods: [String] = []
    var seriesName: String? = nil
}

// MARK: - Service

/// Thin client for the backend's metadata endpoint. The full source chain
/// (Hardcover → Google Books → Open Library, with cover screening and a
/// 100-day cache) runs server-side; the name is kept for historical reasons.
actor GoogleBooksService {

    static let shared = GoogleBooksService()

    // MARK: - Public API

    /// Enrich a list of Claude book results in parallel, updating `onProgress` as each completes.
    func enrichBooks(
        _ books: [ClaudeBookResult],
        onProgress: @Sendable @escaping (Int) -> Void
    ) async throws -> [GoogleBooksMetadata] {

        var results = [GoogleBooksMetadata](
            repeating: Self.fallbackMetadata(for: books[0]),
            count: books.count
        )
        let needsDelay = books.count > 10

        try await withThrowingTaskGroup(of: (Int, GoogleBooksMetadata).self) { group in
            for (index, book) in books.enumerated() {
                group.addTask {
                    if needsDelay && index > 0 {
                        try await Task.sleep(nanoseconds: 50_000_000 * UInt64(index)) // stagger 50ms
                    }
                    let metadata = await self.metadata(forTitle: book.title ?? "", author: book.author)
                        ?? Self.fallbackMetadata(for: book)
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

    /// Look up metadata for a single title/author via the backend.
    /// Returns nil when the title is empty, the request fails, or the
    /// backend has nothing — callers fall back to spine-only metadata.
    func metadata(forTitle title: String, author: String?) async -> GoogleBooksMetadata? {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        // An author alone can't tell us WHICH book is on the shelf.
        guard !trimmedTitle.isEmpty else { return nil }

        var query = [URLQueryItem(name: "title", value: trimmedTitle)]
        if let author, !author.isEmpty {
            query.append(URLQueryItem(name: "author", value: author))
        }

        guard let data = try? await BackendClient.shared.get("/v1/book", query: query),
              let decoded = try? JSONDecoder().decode(BookResponse.self, from: data) else {
            BackendClient.logger.warning("book lookup failed for '\(trimmedTitle, privacy: .public)'")
            return nil
        }

        let book = decoded.book
        BackendClient.logger.info("book '\(trimmedTitle, privacy: .public)' resolved (cached: \(decoded.cached ?? false), cover: \(book.coverImageURL != nil), rating: \(book.averageRating != nil))")
        return GoogleBooksMetadata(
            title:         book.title?.isEmpty == false ? book.title! : trimmedTitle,
            author:        book.author ?? "",
            isbn:          book.isbn,
            coverImageURL: book.coverImageURL,
            summary:       book.summary,
            genres:        book.genres ?? [],
            averageRating: book.averageRating,
            ratingsCount:  book.ratingsCount,
            pageCount:     book.pageCount,
            publishedDate: book.publishedDate,
            googleBooksID: book.googleBooksID,
            hardcoverSlug: book.hardcoverSlug,
            moods:         book.moods ?? [],
            seriesName:    book.seriesName
        )
    }

    // MARK: - Cover screening (used by the on-device backfill)

    enum CoverVerdict {
        case real
        case fake
        case unknown   // couldn't download right now — don't record a verdict
    }

    /// Screens legacy stored Google covers: the content server serves a fake
    /// "image not available" JPEG with HTTP 200 for coverless volumes. The
    /// reliable tells are in the image itself:
    /// - the placeholder is ~9 KB at 575×750 (≈0.02 bytes/pixel) while real
    ///   covers at that size are 10–20× denser
    /// - some coverless volumes serve a degenerate wide strip (e.g. 575×92)
    static func coverVerdict(for urlString: String?) async -> CoverVerdict {
        guard let urlString,
              urlString.contains("books.google.com"),
              let url = URL(string: urlString) else { return .real }  // non-Google sources are trusted

        for attempt in 1...2 {
            guard let (data, response) = try? await URLSession.shared.data(from: url),
                  let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode) else {
                if attempt == 1 {
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    continue
                }
                return .unknown
            }
            guard let image = UIImage(data: data) else { return .fake }

            let width = image.size.width * image.scale
            let height = image.size.height * image.scale
            guard width > 0, height > 0 else { return .fake }
            if height / width < 0.8 { return .fake }  // wide strip, not a book cover

            let pixels = width * height
            if pixels >= 100_000, Double(data.count) / Double(pixels) < 0.05 {
                return .fake
            }
            return .real
        }
        return .unknown
    }

    // MARK: - Private Helpers

    private struct BookResponse: Decodable {
        struct Payload: Decodable {
            let title: String?
            let author: String?
            let isbn: String?
            let coverImageURL: String?
            let summary: String?
            let genres: [String]?
            let averageRating: Double?
            let ratingsCount: Int?
            let pageCount: Int?
            let publishedDate: String?
            let googleBooksID: String?
            let hardcoverSlug: String?
            let moods: [String]?
            let seriesName: String?
        }
        let book: Payload
        let cached: Bool?
    }

    private static func fallbackMetadata(for book: ClaudeBookResult) -> GoogleBooksMetadata {
        GoogleBooksMetadata(
            title:         book.title ?? "",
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
