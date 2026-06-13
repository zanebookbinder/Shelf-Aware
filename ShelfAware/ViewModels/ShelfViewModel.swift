import Foundation

@MainActor
class ShelfViewModel: ObservableObject {

    enum SortOrder: String, CaseIterable, Identifiable {
        case relevance   = "Relevance"
        case ratingHigh  = "Rating: High to Low"
        case ratingLow   = "Rating: Low to High"
        case titleAZ     = "Title A–Z"
        case authorAZ    = "Author A–Z"

        var id: String { rawValue }
    }

    var shelf: Shelf

    @Published var searchText: String      = ""
    @Published var selectedGenres: Set<String> = []
    @Published var minimumRating: Double   = 0.0
    @Published var sortOrder: SortOrder    = .relevance

    init(shelf: Shelf) {
        self.shelf = shelf
    }

    var filteredBooks: [Book] {
        var books = shelf.books

        // Search
        if !searchText.isEmpty {
            let query = searchText.lowercased()
            books = books.filter {
                $0.title.lowercased().contains(query) ||
                $0.author.lowercased().contains(query)
            }
        }

        // Genre filter
        if !selectedGenres.isEmpty {
            books = books.filter { book in
                !Set(book.genres).isDisjoint(with: selectedGenres)
            }
        }

        // Rating filter
        if minimumRating > 0 {
            books = books.filter { ($0.averageRating ?? 0) >= minimumRating }
        }

        // Sort
        switch sortOrder {
        case .relevance:
            break // preserve original order
        case .ratingHigh:
            books.sort { ($0.averageRating ?? 0) > ($1.averageRating ?? 0) }
        case .ratingLow:
            books.sort { ($0.averageRating ?? 0) < ($1.averageRating ?? 0) }
        case .titleAZ:
            books.sort { $0.title.lowercased() < $1.title.lowercased() }
        case .authorAZ:
            books.sort { $0.author.lowercased() < $1.author.lowercased() }
        }

        return books
    }

    var availableGenres: [String] {
        let allGenres = shelf.books.flatMap { $0.genres }
        let unique = Array(Set(allGenres)).sorted()
        return unique
    }

    // MARK: - Ranking ("best on this shelf")

    /// Rated books ordered by a confidence-weighted score, so a 5.0 from a
    /// handful of ratings doesn't outrank a 4.4 from thousands.
    var rankedBooks: [Book] {
        shelf.books
            .compactMap { book in weightedScore(book).map { (book, $0) } }
            .sorted { $0.1 > $1.1 }
            .map { $0.0 }
    }

    /// The shelf's standout reads — the top of the ranking.
    var topPicks: [Book] {
        Array(rankedBooks.prefix(8))
    }

    // MARK: - Browse categories

    /// One labelled horizontal row in the Collections view.
    struct Category: Identifiable {
        let id: String
        let title: String
        let systemImage: String
        let books: [Book]
    }

    /// Books Claude flagged as personal recommendations, in its ranked order.
    var claudesPicks: [Book] {
        shelf.books
            .filter { $0.claudePickRank != nil }
            .sorted { ($0.claudePickRank ?? .max) < ($1.claudePickRank ?? .max) }
    }

    /// Short books — a "something I can finish" row.
    var quickReads: [Book] {
        byScore(shelf.books.filter { ($0.pageCount ?? .max) <= 250 })
    }

    /// Published within the last three years.
    var freshReleases: [Book] {
        let cutoff = currentYear - 3
        return byScore(shelf.books.filter { book in
            guard let year = publicationYear(book) else { return false }
            return year >= cutoff
        })
    }

    /// Books that belong to a series, grouped is unnecessary — just list them.
    var seriesBooks: [Book] {
        byScore(shelf.books.filter { ($0.seriesName?.isEmpty == false) })
    }

    /// One row per prominent mood (most-represented moods first), each with the
    /// books that carry that mood.
    var moodCategories: [Category] {
        var counts: [String: [Book]] = [:]
        for book in shelf.books {
            for mood in book.moods {
                counts[mood, default: []].append(book)
            }
        }
        return counts
            .filter { $0.value.count >= 2 }
            .sorted { $0.value.count > $1.value.count }
            .prefix(4)
            .map { Category(id: "mood-\($0.key)", title: $0.key,
                            systemImage: "theatermasks.fill", books: byScore($0.value)) }
    }

    // MARK: - Category helpers

    private func byScore(_ books: [Book]) -> [Book] {
        books.sorted { (weightedScore($0) ?? -1) > (weightedScore($1) ?? -1) }
    }

    private var currentYear: Int {
        Calendar.current.component(.year, from: Date())
    }

    /// Pull a 4-digit year out of a date string like "2018", "2018-01-01".
    private func publicationYear(_ book: Book) -> Int? {
        guard let date = book.publishedDate,
              let match = date.range(of: #"\d{4}"#, options: .regularExpression) else { return nil }
        return Int(date[match])
    }

    /// A strong rating from a comparatively small audience — a likely
    /// under-the-radar find rather than an established bestseller.
    func isHiddenGem(_ book: Book) -> Bool {
        guard let rating = book.averageRating, rating >= 4.2,
              let count = book.ratingsCount, count >= 10 else { return false }
        return count < medianRatingsCount
    }

    /// Bayesian (IMDb-style) weighted rating: pulls low-sample averages toward
    /// a prior mean until enough ratings accumulate to trust the book's own.
    private func weightedScore(_ book: Book) -> Double? {
        guard let rating = book.averageRating else { return nil }
        let v = Double(book.ratingsCount ?? 0)
        let m = 25.0   // ratings needed before the book's own average dominates
        let c = 3.8    // prior mean rating for books
        return (v / (v + m)) * rating + (m / (v + m)) * c
    }

    private var medianRatingsCount: Int {
        let counts = shelf.books.compactMap { $0.ratingsCount }.sorted()
        guard !counts.isEmpty else { return 0 }
        return counts[counts.count / 2]
    }

    func toggleGenre(_ genre: String) {
        if selectedGenres.contains(genre) {
            selectedGenres.remove(genre)
        } else {
            selectedGenres.insert(genre)
        }
    }

    func clearFilters() {
        searchText = ""
        selectedGenres = []
        minimumRating = 0.0
        sortOrder = .relevance
    }
}
