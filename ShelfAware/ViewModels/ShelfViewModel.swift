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
