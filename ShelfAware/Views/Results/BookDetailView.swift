import SwiftUI

struct BookDetailView: View {
    let book: Book
    let shelf: Shelf

    @Environment(\.modelContext) private var modelContext
    @State private var showShelfImage = false
    @State private var summaryExpanded = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Cover image
                coverSection

                // Details
                VStack(alignment: .leading, spacing: 20) {
                    // Title + Author
                    VStack(alignment: .leading, spacing: 6) {
                        if book.title.isEmpty {
                            Text("Unknown Title")
                                .font(.custom("Georgia", size: 24))
                                .fontWeight(.bold)
                                .italic()
                                .foregroundColor(.secondary)

                            Label("ShelfAware couldn't read the title on this spine", systemImage: "questionmark.circle")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        } else {
                            Text(book.title)
                                .font(.custom("Georgia", size: 24))
                                .fontWeight(.bold)
                                .foregroundColor(.shelfBrown)
                        }

                        if !book.author.isEmpty {
                            Text(book.author)
                                .font(.title3)
                                .foregroundColor(.secondary)
                        }

                        if let date = book.publishedDate {
                            Text(date)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    // Star rating
                    if let rating = book.averageRating {
                        HStack(spacing: 6) {
                            StarRatingView(rating: rating, size: 20)
                            Text(String(format: "%.1f", rating))
                                .font(.headline)
                                .foregroundColor(.shelfBrown)
                            if let count = book.ratingsCount {
                                Text("(\(count.formatted()) ratings)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }

                    // Genre chips
                    if !book.genres.isEmpty {
                        FlowLayout(spacing: 6) {
                            ForEach(book.genres, id: \.self) { genre in
                                GenreChip(text: genre)
                            }
                        }
                    }

                    // Locate on Shelf + external links — kept above the fold,
                    // before Summary/Details.
                    if book.location != nil {
                        Button {
                            showShelfImage = true
                        } label: {
                            Label("Locate on Shelf", systemImage: "mappin.and.ellipse")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(.shelfBrown)
                    }

                    actionButtons

                    Divider()

                    // Summary
                    if let summary = book.summary {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Summary")
                                .font(.headline)
                                .foregroundColor(.shelfBrown)

                            Text(summary)
                                .font(.body)
                                .foregroundColor(.primary)
                                .lineLimit(summaryExpanded ? nil : 4)

                            Button(summaryExpanded ? "Show less" : "Read more") {
                                withAnimation { summaryExpanded.toggle() }
                            }
                            .font(.caption.bold())
                            .foregroundColor(.shelfTeal)
                        }

                        Divider()
                    }

                    // Metadata grid
                    metadataSection
                }
                .padding()
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    book.isSaved.toggle()
                    try? modelContext.save()
                } label: {
                    Image(systemName: book.isSaved ? "bookmark.fill" : "bookmark")
                        .foregroundColor(.shelfTeal)
                }
            }
        }
        .background(Color.shelfCream.ignoresSafeArea())
        .sheet(isPresented: $showShelfImage) {
            NavigationStack {
                ShelfImageView(shelf: shelf, highlightedBook: book)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { showShelfImage = false }
                        }
                    }
            }
        }
    }

    // MARK: - Sections

    private var coverSection: some View {
        ZStack(alignment: .bottom) {
            // Background gradient behind cover
            LinearGradient(
                colors: [Color.shelfBrown.opacity(0.3), Color.shelfCream],
                startPoint: .top,
                endPoint:   .bottom
            )
            .frame(height: 280)

            RemoteImage(urlString: book.coverImageURL) { img in
                img.resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(height: 240)
                    .cornerRadius(8)
                    .shadow(radius: 12)
                    .padding(.bottom, 16)
            } placeholder: {
                placeholderCover
            }
        }
    }

    private var placeholderCover: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(Color.shelfBrown.opacity(0.2))
            .frame(width: 130, height: 190)
            .overlay(
                Image(systemName: "book.closed.fill")
                    .font(.system(size: 40))
                    .foregroundColor(.shelfBrown.opacity(0.4))
            )
            .padding(.bottom, 16)
    }

    private var metadataSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Details")
                .font(.headline)
                .foregroundColor(.shelfBrown)

            if let pages = book.pageCount {
                MetadataRow(label: "Pages", value: "\(pages)")
            }
            if let isbn = book.isbn {
                MetadataRow(label: "ISBN", value: isbn)
            }
            if let googleID = book.googleBooksID {
                MetadataRow(label: "Google Books ID", value: googleID)
            }
        }
    }

    private var actionButtons: some View {
        VStack(spacing: 12) {
            if let slug = book.hardcoverSlug,
               let url = URL(string: "https://hardcover.app/books/\(slug)") {
                Link(destination: url) {
                    Label("View Book on Hardcover", systemImage: "book")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.shelfTeal)
            }

            if let amazonURL {
                Link(destination: amazonURL) {
                    Label("View Book on Amazon", systemImage: "cart")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.shelfTeal)
            }
        }
    }

    /// Amazon search results for this title + author; the user picks the
    /// exact listing from there.
    private var amazonURL: URL? {
        guard !book.title.isEmpty else { return nil }
        var components = URLComponents(string: "https://www.amazon.com/s")
        let query = book.author.isEmpty ? book.title : "\(book.title) \(book.author)"
        components?.queryItems = [URLQueryItem(name: "k", value: query)]
        return components?.url
    }
}

// MARK: - Supporting Views

private struct MetadataRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .frame(width: 120, alignment: .leading)
            Text(value)
                .font(.subheadline)
                .foregroundColor(.primary)
        }
    }
}

struct StarRatingView: View {
    let rating: Double
    var size: CGFloat = 16

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { star in
                Image(systemName: starName(for: star))
                    .font(.system(size: size))
                    .foregroundColor(.shelfGold)
            }
        }
    }

    private func starName(for star: Int) -> String {
        let filled = Double(star) <= rating
        let half   = Double(star) - 0.5 <= rating && Double(star) > rating
        if filled { return "star.fill" }
        if half   { return "star.leadinghalf.filled" }
        return "star"
    }
}

struct GenreChip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.bold())
            .foregroundColor(.shelfTeal)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(Color.shelfTeal.opacity(0.12))
            )
    }
}

/// Simple flowing layout for chips
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rowWidth: CGFloat  = 0
        var totalHeight: CGFloat = 0
        var rowHeight: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if rowWidth + size.width > maxWidth && rowWidth > 0 {
                totalHeight += rowHeight + spacing
                rowWidth  = 0
                rowHeight = 0
            }
            rowWidth  += size.width + spacing
            rowHeight  = max(rowHeight, size.height)
        }
        totalHeight += rowHeight
        return CGSize(width: maxWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

#Preview {
    NavigationStack {
        BookDetailView(
            book: Book(
                title:         "The Great Gatsby",
                author:        "F. Scott Fitzgerald",
                summary:       "A novel set in the Jazz Age about the mysterious millionaire Jay Gatsby.",
                genres:        ["Fiction", "Classic"],
                averageRating: 3.9,
                ratingsCount:  4200000,
                pageCount:     180,
                publishedDate: "1925",
                shelfID:       UUID()
            ),
            shelf: Shelf(imageData: Data())
        )
    }
}
