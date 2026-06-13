import SwiftUI

struct ResultsView: View {
    let shelf: Shelf

    @Environment(\.modelContext) private var modelContext
    @StateObject private var viewModel: ShelfViewModel
    @State private var showFilterSheet  = false
    @State private var showShelfImage   = false
    @State private var viewMode: ViewMode = .collections

    enum ViewMode: String, CaseIterable {
        case collections = "Collections"
        case allBooks    = "All Books"
    }

    init(shelf: Shelf) {
        self.shelf = shelf
        _viewModel = StateObject(wrappedValue: ShelfViewModel(shelf: shelf))
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.shelfCream.ignoresSafeArea()

            VStack(spacing: 0) {
                modeToggle

                if viewMode == .collections {
                    collectionsView
                } else {
                    allBooksView
                }
            }

            // FAB — View Shelf
            fabButton
        }
        .navigationTitle("\(shelf.books.count) Book\(shelf.books.count == 1 ? "" : "s") Found")
        .navigationBarTitleDisplayMode(.large)
        .task { await MetadataBackfillService.backfill(shelf.books, in: modelContext) }
        .sheet(isPresented: $showFilterSheet) {
            FilterSheet(viewModel: viewModel)
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showShelfImage) {
            NavigationStack {
                ShelfImageView(shelf: shelf)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { showShelfImage = false }
                        }
                    }
            }
        }
    }

    // MARK: - Mode toggle

    private var modeToggle: some View {
        Picker("View", selection: $viewMode) {
            ForEach(ViewMode.allCases, id: \.self) { mode in
                Text(mode.rawValue).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color.shelfCream)
    }

    // MARK: - Collections (curated horizontal rows)

    private var collectionsView: some View {
        Group {
            if hasAnyCollection {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 22) {
                        categoryRow("Top Picks on This Shelf", "trophy.fill", viewModel.topPicks, ranked: true)
                        categoryRow("Claude's Picks", "sparkles", viewModel.claudesPicks, usesClaudeLogo: true)
                        categoryRow("Quick Reads", "bolt.fill", viewModel.quickReads)
                        categoryRow("Fresh Off the Press", "sparkles", viewModel.freshReleases)
                        ForEach(viewModel.moodCategories) { cat in
                            categoryRow(cat.title, cat.systemImage, cat.books)
                        }
                        categoryRow("Part of a Series", "books.vertical.fill", viewModel.seriesBooks)
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 90)
                }
            } else {
                collectionsEmptyState
            }
        }
    }

    @ViewBuilder
    private func categoryRow(_ title: String, _ icon: String, _ books: [Book], ranked: Bool = false, usesClaudeLogo: Bool = false) -> some View {
        if books.count >= 2 {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    if usesClaudeLogo {
                        ClaudeLogo(size: 18)
                    } else {
                        Image(systemName: icon)
                            .foregroundColor(ranked ? .shelfGold : .shelfTeal)
                    }
                    Text(title)
                        .font(.headline)
                        .foregroundColor(.shelfBrown)
                }
                .padding(.horizontal)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(Array(books.enumerated()), id: \.element.id) { index, book in
                            NavigationLink {
                                BookDetailView(book: book, shelf: shelf)
                            } label: {
                                TopPickCard(
                                    book: book,
                                    rank: ranked && index < 3 ? index + 1 : nil,
                                    isHiddenGem: viewModel.isHiddenGem(book)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var hasAnyCollection: Bool {
        viewModel.topPicks.count >= 2
            || viewModel.claudesPicks.count >= 2
            || viewModel.quickReads.count >= 2
            || viewModel.freshReleases.count >= 2
            || !viewModel.moodCategories.isEmpty
            || viewModel.seriesBooks.count >= 2
    }

    private var collectionsEmptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "square.stack.3d.up.slash")
                .font(.system(size: 40))
                .foregroundColor(.shelfBrown.opacity(0.3))
            Text("Not enough book details yet\nto group these into collections.")
                .font(.headline)
                .foregroundColor(.shelfBrown.opacity(0.6))
                .multilineTextAlignment(.center)
            Button("View All Books") { viewMode = .allBooks }
                .tint(.shelfTeal)
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - All Books (searchable flat list)

    private var allBooksView: some View {
        VStack(spacing: 0) {
            searchBar

            if !viewModel.selectedGenres.isEmpty {
                activeGenreChips
            }

            if viewModel.filteredBooks.isEmpty {
                emptyState
            } else {
                bookList
            }
        }
    }

    // MARK: - Sub-views

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("Search books…", text: $viewModel.searchText)
                    .autocorrectionDisabled()
                if !viewModel.searchText.isEmpty {
                    Button {
                        viewModel.searchText = ""
                    } label: {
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

            Button {
                showFilterSheet = true
            } label: {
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
                ForEach(Array(viewModel.selectedGenres).sorted(), id: \.self) { genre in
                    Button {
                        viewModel.toggleGenre(genre)
                    } label: {
                        HStack(spacing: 4) {
                            Text(genre)
                                .font(.caption.bold())
                            Image(systemName: "xmark")
                                .font(.system(size: 9))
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

    private var bookList: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(viewModel.filteredBooks, id: \.id) { book in
                    NavigationLink {
                        BookDetailView(book: book, shelf: shelf)
                    } label: {
                        BookCard(book: book, shelf: shelf)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, 90) // space for FAB
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40))
                .foregroundColor(.shelfBrown.opacity(0.3))
            Text("No books match your filters")
                .font(.headline)
                .foregroundColor(.shelfBrown.opacity(0.6))
            Button("Clear Filters") {
                viewModel.clearFilters()
            }
            .tint(.shelfTeal)
            Spacer()
        }
    }

    private var fabButton: some View {
        Button {
            showShelfImage = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "photo.fill")
                Text("View Shelf")
                    .font(.subheadline.bold())
            }
            .foregroundColor(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(
                Capsule()
                    .fill(Color.shelfBrown)
                    .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 4)
            )
        }
        .padding(.trailing, 20)
        .padding(.bottom, 28)
    }

    private var hasActiveFilters: Bool {
        !viewModel.selectedGenres.isEmpty || viewModel.minimumRating > 0 || viewModel.sortOrder != .relevance
    }
}

// MARK: - TopPickCard

private struct TopPickCard: View {
    let book: Book
    var rank: Int? = nil
    let isHiddenGem: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                RemoteImage(urlString: book.coverImageURL) { img in
                    img.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.shelfBrown.opacity(0.15))
                        .overlay(
                            Image(systemName: "book.closed")
                                .foregroundColor(.shelfBrown.opacity(0.4))
                        )
                }
                .frame(width: 112, height: 168)
                .clipped()
                .cornerRadius(8)

                if rank != nil {
                    rankBadge
                        .padding(5)
                }
            }

            Text(book.title.isEmpty ? "Unknown Title" : book.title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.shelfBrown)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            if let rating = book.averageRating {
                HStack(spacing: 3) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.shelfGold)
                    Text(String(format: "%.1f", rating))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    if let count = book.ratingsCount {
                        Text("(\(compactCount(count)))")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }

            if isHiddenGem {
                Text("Hidden gem")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.shelfTeal)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.shelfTeal.opacity(0.15)))
            }
        }
        .frame(width: 112)
    }

    private var rankBadge: some View {
        Image(systemName: "medal.fill")
            .font(.system(size: 20))
            .foregroundStyle(rankColor)
            .frame(width: 32, height: 32)
            .background(
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
            )
    }

    private var rankColor: Color {
        switch rank ?? 0 {
        case 1:  return Color(red: 0.91, green: 0.72, blue: 0.23) // gold
        case 2:  return Color(red: 0.73, green: 0.74, blue: 0.78) // silver
        default: return Color(red: 0.80, green: 0.50, blue: 0.25) // bronze
        }
    }

    private func compactCount(_ n: Int) -> String {
        n >= 1000 ? String(format: "%.1fk", Double(n) / 1000) : "\(n)"
    }
}

// MARK: - FilterSheet

private struct FilterSheet: View {
    @ObservedObject var viewModel: ShelfViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                // Sort Order
                Section("Sort") {
                    Picker("Sort by", selection: $viewModel.sortOrder) {
                        ForEach(ShelfViewModel.SortOrder.allCases) { order in
                            Text(order.rawValue).tag(order)
                        }
                    }
                    .pickerStyle(.menu)
                }

                // Minimum Rating
                Section("Minimum Rating") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(viewModel.minimumRating > 0
                                 ? String(format: "%.1f+ stars", viewModel.minimumRating)
                                 : "Any rating")
                            Spacer()
                            if viewModel.minimumRating > 0 {
                                Button("Clear") { viewModel.minimumRating = 0 }
                                    .font(.caption)
                                    .tint(.shelfTeal)
                            }
                        }
                        Slider(value: $viewModel.minimumRating, in: 0...5, step: 0.5)
                            .tint(.shelfGold)
                    }
                }

                // Genres
                if !viewModel.availableGenres.isEmpty {
                    Section("Genres") {
                        ForEach(viewModel.availableGenres, id: \.self) { genre in
                            Button {
                                viewModel.toggleGenre(genre)
                            } label: {
                                HStack {
                                    Text(genre)
                                        .foregroundColor(.primary)
                                    Spacer()
                                    if viewModel.selectedGenres.contains(genre) {
                                        Image(systemName: "checkmark")
                                            .foregroundColor(.shelfTeal)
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
                    Button("Reset") { viewModel.clearFilters() }
                        .tint(.red)
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        ResultsView(shelf: Shelf(imageData: Data()))
    }
    .modelContainer(for: [Shelf.self, Book.self], inMemory: true)
}
