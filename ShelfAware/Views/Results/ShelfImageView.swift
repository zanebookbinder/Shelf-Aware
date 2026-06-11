import SwiftUI

struct ShelfImageView: View {
    let shelf: Shelf
    var highlightedBook: Book? = nil

    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var selectedBook: Book? = nil
    @State private var pulseAnimation = false

    private let spineColors: [Color] = [.shelfSpine1, .shelfSpine2, .shelfSpine3, .shelfGold, .shelfTeal]

    var body: some View {
        GeometryReader { geo in
            if let image = UIImage(data: shelf.imageData) {
                let dr = displayRect(for: image, in: geo.size)
                ZStack(alignment: .topLeading) {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: geo.size.width, height: geo.size.height)

                    overlaysContent(displayRect: dr, geoSize: geo.size)
                }
                .scaleEffect(scale, anchor: .center)
                .offset(offset)
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in scale = min(max(lastScale * value, 1.0), 5.0) }
                        .onEnded   { _ in lastScale = scale }
                )
                .simultaneousGesture(
                    DragGesture()
                        .onChanged { value in
                            offset = CGSize(
                                width:  lastOffset.width  + value.translation.width,
                                height: lastOffset.height + value.translation.height
                            )
                        }
                        .onEnded { _ in lastOffset = offset }
                )
                .onTapGesture(count: 2) {
                    withAnimation(.spring()) {
                        scale = 1.0; lastScale = 1.0
                        offset = .zero; lastOffset = .zero
                    }
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .navigationTitle(highlightedBook == nil ? "Your Shelf" : "Locate on Shelf")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if highlightedBook != nil {
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                    pulseAnimation = true
                }
            }
        }
    }

    @ViewBuilder
    private func overlaysContent(displayRect dr: CGRect, geoSize: CGSize) -> some View {
        let booksToShow: [Book] = highlightedBook.map { h in
            shelf.books.filter { $0.id == h.id }
        } ?? shelf.books

        ForEach(Array(booksToShow.enumerated()), id: \.element.id) { index, book in
            bookOverlay(book: book, index: index, displayRect: dr, geoSize: geoSize)
        }

        if let book = highlightedBook, let location = book.location {
            let rect = overlayRect(for: location, displayRect: dr)
            Text(shelfPosition(for: location))
                .font(.caption.bold())
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.shelfBrown.opacity(0.85)))
                .position(
                    x: min(max(rect.midX, 70), geoSize.width - 70),
                    y: min(rect.maxY + 22, geoSize.height - 20)
                )
                .zIndex(11)
        }

        if let book = selectedBook, let location = book.location {
            let rect = overlayRect(for: location, displayRect: dr)
            BookPopover(book: book)
                .position(
                    x: min(max(rect.midX, 110), geoSize.width - 110),
                    y: max(rect.minY - 50, 50)
                )
                .transition(.scale.combined(with: .opacity))
                .zIndex(10)
        }
    }

    @ViewBuilder
    private func bookOverlay(book: Book, index: Int, displayRect dr: CGRect, geoSize: CGSize) -> some View {
        if let location = book.location {
            let rect = overlayRect(for: location, displayRect: dr)
            let isHighlighted = highlightedBook?.id == book.id
            let color: Color = isHighlighted ? .shelfTeal : spineColors[index % spineColors.count]

            BookSpineOverlay(
                rect: rect, color: color,
                isHighlighted: isHighlighted,
                isSelected: selectedBook?.id == book.id,
                pulseAnimation: pulseAnimation
            )
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) {
                    selectedBook = selectedBook?.id == book.id ? nil : book
                }
            }

        }
    }

    // MARK: - Coordinate helpers

    private func displayRect(for image: UIImage, in viewSize: CGSize) -> CGRect {
        let imgAspect  = image.size.width / image.size.height
        let viewAspect = viewSize.width   / viewSize.height
        if imgAspect > viewAspect {
            let h = viewSize.width / imgAspect
            return CGRect(x: 0, y: (viewSize.height - h) / 2, width: viewSize.width, height: h)
        } else {
            let w = viewSize.height * imgAspect
            return CGRect(x: (viewSize.width - w) / 2, y: 0, width: w, height: viewSize.height)
        }
    }

    private func overlayRect(for location: BookLocation, displayRect dr: CGRect) -> CGRect {
        CGRect(
            x:      dr.minX + location.xMin * dr.width,
            y:      dr.minY + location.yMin * dr.height,
            width:  (location.xMax - location.xMin) * dr.width,
            height: (location.yMax - location.yMin) * dr.height
        )
    }

    private func shelfPosition(for location: BookLocation) -> String {
        let xMid = (location.xMin + location.xMax) / 2.0
        let yMid = (location.yMin + location.yMax) / 2.0
        let h: String
        switch xMid {
        case ..<0.33:       h = "Left side"
        case 0.33..<0.67:   h = "Center"
        default:            h = "Right side"
        }
        let v: String
        switch yMid {
        case ..<0.33:       v = "top"
        case 0.33..<0.67:   v = "middle"
        default:            v = "bottom"
        }
        return "\(h) of \(v) shelf"
    }
}

// MARK: - BookSpineOverlay

private struct BookSpineOverlay: View {
    let rect: CGRect
    let color: Color
    let isHighlighted: Bool
    let isSelected: Bool
    let pulseAnimation: Bool

    var body: some View {
        Rectangle()
            .fill(color.opacity(isSelected ? 0.55 : 0.30))
            .frame(width: rect.width, height: rect.height)
            .overlay(
                RoundedRectangle(cornerRadius: 2)
                    .stroke(
                        isHighlighted ? Color.white : color,
                        lineWidth: isHighlighted ? (pulseAnimation ? 3 : 1.5) : 1.5
                    )
            )
            .position(x: rect.midX, y: rect.midY)
            .animation(.easeInOut(duration: 0.3), value: isSelected)
    }
}

// MARK: - BookPopover

private struct BookPopover: View {
    let book: Book

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(book.title)
                .font(.caption.bold())
                .foregroundColor(.white)
                .lineLimit(2)
            if !book.author.isEmpty {
                Text(book.author)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.8))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.shelfBrown.opacity(0.92))
                .shadow(radius: 4)
        )
        .frame(maxWidth: 200)
    }
}

#Preview {
    NavigationStack {
        ShelfImageView(shelf: Shelf(imageData: Data()))
    }
}
