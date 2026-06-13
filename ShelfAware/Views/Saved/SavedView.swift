import SwiftUI
import SwiftData

struct SavedView: View {
    @Query(filter: #Predicate<Book> { $0.isSaved == true }, sort: \Book.createdAt, order: .reverse)
    private var savedBooks: [Book]

    @Environment(\.modelContext) private var modelContext

    @State private var searchText     = ""
    @State private var selectedGenres: Set<String> = []
    @State private var minimumRating  = 0.0
    @State private var sortOrder      = ShelfViewModel.SortOrder.relevance
    @State private var showFilterSheet = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.shelfCream.ignoresSafeArea()

                if savedBooks.isEmpty {
                    emptyState
                } else {
                    VStack(spacing: 0) {
                        searchBar

                        if !selectedGenres.isEmpty {
                            activeGenreChips
                        }

                        if filteredBooks.isEmpty {
                            noResultsState
                        } else {
                            bookList
                        }
                    }
                }
            }
            .navigationTitle("Bookmarked")
            .navigationBarTitleDisplayMode(.large)
            .task { await MetadataBackfillService.backfill(savedBooks, in: modelContext) }
            .sheet(isPresented: $showFilterSheet) {
                BookmarkFilterSheet(
                    selectedGenres: $selectedGenres,
                    minimumRating:  $minimumRating,
                    sortOrder:      $sortOrder,
                    availableGenres: availableGenres
                )
                .presentationDetents([.medium])
            }
        }
    }

    // MARK: - Search bar

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("Search bookmarked books…", text: $searchText)
                    .autocorrectionDisabled()
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.shelfCard)
                    .shadow(color: .black.opacity(0.05), radius: 4)
            )

            Button { showFilterSheet = true } label: {
                Label("Filter", systemImage: "line.3.horizontal.decrease.circle")
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .foregroundColor(hasActiveFilters ? .shelfTeal : .shelfBrown)
                    .overlay(
                        Group {
                            if hasActiveFilters {
                                Circle()
                                    .fill(Color.shelfTeal)
                                    .frame(width: 8, height: 8)
                                    .offset(x: 8, y: -8)
                            }
                        }
                    )
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color.shelfCream)
    }

    private var activeGenreChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(selectedGenres).sorted(), id: \.self) { genre in
                    Button { selectedGenres.remove(genre) } label: {
                        HStack(spacing: 4) {
                            Text(genre).font(.caption.bold())
                            Image(systemName: "xmark").font(.system(size: 9))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.shelfTeal))
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 6)
        }
    }

    // MARK: - Book list

    private var bookList: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(filteredBooks, id: \.id) { book in
                    if let shelf = book.shelf {
                        NavigationLink {
                            BookDetailView(book: book, shelf: shelf)
                        } label: {
                            BookCard(book: book, shelf: shelf)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
    }

    // MARK: - Empty / no-results states

    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "bookmark")
                .font(.system(size: 52))
                .foregroundColor(.shelfBrown.opacity(0.25))
            Text("No Bookmarked Books")
                .font(.custom("Georgia", size: 22))
                .foregroundColor(.shelfBrown)
            Text("Tap the bookmark on any scanned book to save it here.")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
    }

    private var noResultsState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40))
                .foregroundColor(.shelfBrown.opacity(0.3))
            Text("No books match your filters")
                .font(.headline)
                .foregroundColor(.shelfBrown.opacity(0.6))
            Button("Clear Filters") { clearFilters() }
                .tint(.shelfTeal)
            Spacer()
        }
    }

    // MARK: - Computed helpers

    private var filteredBooks: [Book] {
        var books = savedBooks

        if !searchText.isEmpty {
            let q = searchText.lowercased()
            books = books.filter {
                $0.title.lowercased().contains(q) || $0.author.lowercased().contains(q)
            }
        }

        if !selectedGenres.isEmpty {
            books = books.filter { !Set($0.genres).isDisjoint(with: selectedGenres) }
        }

        if minimumRating > 0 {
            books = books.filter { ($0.averageRating ?? 0) >= minimumRating }
        }

        switch sortOrder {
        case .relevance:  break
        case .ratingHigh: books.sort { ($0.averageRating ?? 0) > ($1.averageRating ?? 0) }
        case .ratingLow:  books.sort { ($0.averageRating ?? 0) < ($1.averageRating ?? 0) }
        case .titleAZ:    books.sort { $0.title.lowercased() < $1.title.lowercased() }
        case .authorAZ:   books.sort { $0.author.lowercased() < $1.author.lowercased() }
        }

        return books
    }

    private var availableGenres: [String] {
        Array(Set(savedBooks.flatMap { $0.genres })).sorted()
    }

    private var hasActiveFilters: Bool {
        !selectedGenres.isEmpty || minimumRating > 0 || sortOrder != .relevance
    }

    private func clearFilters() {
        searchText = ""
        selectedGenres = []
        minimumRating = 0.0
        sortOrder = .relevance
    }


}

// MARK: - Filter sheet

private struct BookmarkFilterSheet: View {
    @Binding var selectedGenres: Set<String>
    @Binding var minimumRating:  Double
    @Binding var sortOrder:      ShelfViewModel.SortOrder
    let availableGenres: [String]

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Sort") {
                    Picker("Sort by", selection: $sortOrder) {
                        ForEach(ShelfViewModel.SortOrder.allCases) { order in
                            Text(order.rawValue).tag(order)
                        }
                    }
                    .pickerStyle(.menu)
                }

                Section("Minimum Rating") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(minimumRating > 0
                                 ? String(format: "%.1f+ stars", minimumRating)
                                 : "Any rating")
                            Spacer()
                            if minimumRating > 0 {
                                Button("Clear") { minimumRating = 0 }
                                    .font(.caption).tint(.shelfTeal)
                            }
                        }
                        Slider(value: $minimumRating, in: 0...5, step: 0.5)
                            .tint(.shelfGold)
                    }
                }

                if !availableGenres.isEmpty {
                    Section("Genres") {
                        ForEach(availableGenres, id: \.self) { genre in
                            Button {
                                if selectedGenres.contains(genre) {
                                    selectedGenres.remove(genre)
                                } else {
                                    selectedGenres.insert(genre)
                                }
                            } label: {
                                HStack {
                                    Text(genre).foregroundColor(.primary)
                                    Spacer()
                                    if selectedGenres.contains(genre) {
                                        Image(systemName: "checkmark").foregroundColor(.shelfTeal)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Filter & Sort")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .destructiveAction) {
                    Button("Reset") {
                        selectedGenres = []
                        minimumRating  = 0.0
                        sortOrder      = .relevance
                    }
                    .tint(.red)
                }
            }
        }
    }
}

#Preview {
    SavedView()
        .modelContainer(for: [Shelf.self, Book.self], inMemory: true)
}
