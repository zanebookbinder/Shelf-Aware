import SwiftUI

struct BookCard: View {
    let book: Book
    let shelf: Shelf

    @Environment(\.modelContext) private var modelContext
    @State private var showShareSheet = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Cover thumbnail
            coverThumbnail

            // Text content
            VStack(alignment: .leading, spacing: 6) {
                if book.title.isEmpty {
                    Label("Couldn't read title", systemImage: "questionmark.circle")
                        .font(.headline.italic())
                        .foregroundColor(.secondary)
                } else {
                    Text(book.title)
                        .font(.headline)
                        .foregroundColor(.shelfBrown)
                        .lineLimit(2)
                }

                if !book.author.isEmpty {
                    Text(book.author)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                // Genre chips (up to 2)
                if !book.genres.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(book.genres.prefix(2), id: \.self) { genre in
                            GenreChip(text: genre)
                        }
                    }
                }

                // Star rating
                if let rating = book.averageRating {
                    HStack(spacing: 4) {
                        StarRatingView(rating: rating, size: 12)
                        Text(String(format: "%.1f", rating))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Spacer()

            // Save / unsave bookmark
            Button {
                book.isSaved.toggle()
                try? modelContext.save()
            } label: {
                Image(systemName: book.isSaved ? "bookmark.fill" : "bookmark")
                    .font(.title3)
                    .foregroundColor(.shelfTeal)
            }
            .buttonStyle(.borderless)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.shelfCard)
                .shadow(color: .black.opacity(0.05), radius: 6, x: 0, y: 2)
        )
        .contextMenu {
            ShareLink(item: shareText) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
    }

    private var coverThumbnail: some View {
        RemoteImage(urlString: book.coverImageURL) { img in
            img.resizable()
                .aspectRatio(contentMode: .fill)
        } placeholder: {
            placeholderThumb
        }
        .frame(width: 60, height: 90)
        .clipped()
        .cornerRadius(6)
    }

    private var placeholderThumb: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Color.shelfBrown.opacity(0.15))
            .overlay(
                Image(systemName: "book.closed")
                    .foregroundColor(.shelfBrown.opacity(0.5))
            )
    }

    private var shareText: String {
        var parts = [book.title]
        if !book.author.isEmpty { parts.append("by \(book.author)") }
        if let rating = book.averageRating {
            parts.append(String(format: "⭐️ %.1f", rating))
        }
        parts.append("Found with ShelfAware")
        return parts.joined(separator: "\n")
    }
}

#Preview {
    BookCard(
        book: Book(
            title:         "The Great Gatsby",
            author:        "F. Scott Fitzgerald",
            genres:        ["Fiction", "Classic"],
            averageRating: 3.9,
            shelfID:       UUID()
        ),
        shelf: Shelf(imageData: Data())
    )
    .padding()
    .background(Color.shelfCream)
}
