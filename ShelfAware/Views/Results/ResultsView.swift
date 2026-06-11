import SwiftUI

struct ResultsView: View {
    let shelf: Shelf

    @StateObject private var viewModel: ShelfViewModel
    @State private var showFilterSheet  = false
    @State private var showShelfImage   = false

    init(shelf: Shelf) {
        self.shelf = shelf
        _viewModel = StateObject(wrappedValue: ShelfViewModel(shelf: shelf))
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.shelfCream.ignoresSafeArea()

            VStack(spacing: 0) {
                // Search + Filter bar
                searchBar

                // Active genre filter chips
                if !viewModel.selectedGenres.isEmpty {
                    activeGenreChips
                }

                // Book list
                if viewModel.filteredBooks.isEmpty {
                    emptyState
                } else {
                    bookList
                }
            }

            // FAB — View Shelf
            fabButton
        }
        .navigationTitle("\(shelf.books.count) Book\(shelf.books.count == 1 ? "" : "s") Found")
        .navigationBarTitleDisplayMode(.large)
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
                    .fill(Color(.systemBackground))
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
