import SwiftUI

struct HistoryRowView: View {
    let shelf: Shelf

    private var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: shelf.capturedAt)
    }

    var body: some View {
        HStack(spacing: 12) {
            // Thumbnail
            thumbnailView
                .frame(width: 60, height: 60)
                .cornerRadius(8)

            // Text
            VStack(alignment: .leading, spacing: 4) {
                Text(formattedDate)
                    .font(.headline)
                    .foregroundColor(.shelfBrown)
                    .lineLimit(1)

                Text("\(shelf.books.count) book\(shelf.books.count == 1 ? "" : "s")")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var thumbnailView: some View {
        if let thumbData = shelf.thumbnailData, let uiImage = UIImage(data: thumbData) {
            Image(uiImage: uiImage)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.shelfBrown.opacity(0.15))
                .overlay(
                    Image(systemName: "books.vertical.fill")
                        .foregroundColor(.shelfBrown.opacity(0.5))
                )
        }
    }
}

#Preview {
    HistoryRowView(shelf: Shelf(imageData: Data()))
        .padding()
}
