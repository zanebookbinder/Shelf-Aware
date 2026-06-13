import SwiftUI
import SwiftData

struct ShelfImageView: View {
    let shelf: Shelf
    var highlightedBook: Book? = nil

    @Environment(\.modelContext) private var modelContext
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        VStack(spacing: 0) {
            if let book = highlightedBook {
                locationCard(for: book)
            }

            GeometryReader { geo in
                if let image = UIImage(data: shelf.imageData) {
                    let dr = displayRect(for: image, in: geo.size)
                    ZStack(alignment: .topLeading) {
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: geo.size.width, height: geo.size.height)

                        if let book = highlightedBook, let location = book.location {
                            highlightBox(for: location, displayRect: dr)
                        }
                    }
                    .scaleEffect(scale, anchor: .center)
                    .offset(offset)
                    .frame(width: geo.size.width, height: geo.size.height)
                    // Clip so a zoomed image can't spill up over the nav bar
                    // (the "Done" / "Your Shelf" header).
                    .clipped()
                    .contentShape(Rectangle())
                    // Pinch zooms toward the pinch point (not just the center);
                    // drag pans while zoomed. Offset is clamped to the image's
                    // own edges so you never pan into the black letterbox.
                    .gesture(
                        MagnifyGesture()
                            .onChanged { value in
                                let newScale = min(max(lastScale * value.magnification, 1.0), 5.0)
                                // Pinch midpoint relative to the view center.
                                let px = value.startLocation.x - geo.size.width / 2
                                let py = value.startLocation.y - geo.size.height / 2
                                let ratio = newScale / scale
                                let zoomed = CGSize(
                                    width:  px - (px - offset.width)  * ratio,
                                    height: py - (py - offset.height) * ratio
                                )
                                scale = newScale
                                offset = clampedOffset(zoomed, displayRect: dr, in: geo.size)
                            }
                            .onEnded { _ in
                                lastScale = scale
                                lastOffset = offset
                            }
                    )
                    .simultaneousGesture(
                        DragGesture()
                            .onChanged { value in
                                guard scale > 1 else { return }
                                let proposed = CGSize(
                                    width:  lastOffset.width  + value.translation.width,
                                    height: lastOffset.height + value.translation.height
                                )
                                offset = clampedOffset(proposed, displayRect: dr, in: geo.size)
                            }
                            .onEnded { _ in
                                lastOffset = offset
                            }
                    )
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .navigationTitle(highlightedBook == nil ? "Your Shelf" : "Locate on Shelf")
        .navigationBarTitleDisplayMode(.inline)
        .task { await refineLegacyLocationsIfNeeded() }
    }

    /// Keeps the pan within the zoomed image's edges (using the fitted display
    /// rect, not the full view, so you can't pan into the letterbox). At scale 1
    /// the only valid offset is zero, so zooming back out re-centers.
    private func clampedOffset(_ proposed: CGSize, displayRect dr: CGRect, in viewSize: CGSize) -> CGSize {
        let maxX = max(0, (dr.width  * scale - viewSize.width)  / 2)
        let maxY = max(0, (dr.height * scale - viewSize.height) / 2)
        return CGSize(
            width:  min(max(proposed.width,  -maxX), maxX),
            height: min(max(proposed.height, -maxY), maxY)
        )
    }

    /// Shelves scanned before OCR-snapped locations existed carry coarse boxes
    /// that can sit a full spine away from the real book. Refine them once,
    /// in place, the first time this shelf's boxes are shown.
    private func refineLegacyLocationsIfNeeded() async {
        guard !shelf.locationsRefined,
              let image = UIImage(data: shelf.imageData) else { return }

        let books = shelf.books.filter { !$0.title.isEmpty && $0.location != nil }
        let queries = books.compactMap { book -> SpineLocatorService.Query? in
            guard let loc = book.location else { return nil }
            return SpineLocatorService.Query(
                title: book.title,
                author: book.author.isEmpty ? nil : book.author,
                xCenterHint: (loc.xMin + loc.xMax) / 2,
                yMin: loc.yMin,
                yMax: loc.yMax
            )
        }

        let refined = await SpineLocatorService.refineLocations(for: queries, in: image)
        for (book, location) in zip(books, refined) {
            if let location { book.location = location }
        }
        shelf.locationsRefined = true
        try? modelContext.save()
    }

    // MARK: - Location card

    @ViewBuilder
    private func locationCard(for book: Book) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if book.title.isEmpty {
                Text("Unknown Title")
                    .font(.headline.italic())
                    .foregroundColor(.white.opacity(0.7))
            } else {
                Text(book.title)
                    .font(.headline)
                    .foregroundColor(.white)
                    .lineLimit(2)
            }

            if let location = book.location {
                HStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse")
                    Text(shelfPosition(for: location))
                }
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.85))
            }
            if let spine = book.spineColor {
                colorRow(icon: "book.closed.fill", label: "Book color:", colorName: spine)
            }
            if let text = book.textColor {
                colorRow(icon: "textformat", label: "Text color:", colorName: text)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(Color(white: 0.12))
    }

    private func colorRow(icon: String, label: String, colorName: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text(label)
            Text(colorName.localizedCapitalized)
                .fontWeight(.medium)
        }
        .font(.subheadline)
        .foregroundColor(displayColor(for: colorName))
    }

    /// Render the row in the color it names, unless that color would be
    /// hard to read against the near-black card background.
    private func displayColor(for name: String) -> Color {
        guard var rgb = Self.namedColor(in: name) else { return .white.opacity(0.85) }

        let lowered = name.lowercased()
        if lowered.contains("dark") || lowered.contains("deep") {
            rgb = (rgb.r * 0.7, rgb.g * 0.7, rgb.b * 0.7)
        } else if lowered.contains("light") || lowered.contains("pale") || lowered.contains("pastel") {
            rgb = (rgb.r + (1 - rgb.r) * 0.4, rgb.g + (1 - rgb.g) * 0.4, rgb.b + (1 - rgb.b) * 0.4)
        }

        // Too dark to stand out on the dark card → fall back to default white
        let luminance = 0.299 * rgb.r + 0.587 * rgb.g + 0.114 * rgb.b
        guard luminance > 0.2 else { return .white.opacity(0.85) }

        return Color(red: rgb.r, green: rgb.g, blue: rgb.b)
    }

    /// Best-effort mapping from Claude's plain-English color description
    /// (e.g. "dark teal", "cream") to an RGB value. Longest keyword wins so
    /// "turquoise" isn't matched as something shorter it contains.
    private static func namedColor(in name: String) -> (r: Double, g: Double, b: Double)? {
        let palette: [String: (Double, Double, Double)] = [
            "black": (0.1, 0.1, 0.1), "charcoal": (0.25, 0.25, 0.27),
            "white": (1, 1, 1), "ivory": (1, 0.98, 0.88), "cream": (0.99, 0.96, 0.86),
            "beige": (0.87, 0.80, 0.66), "tan": (0.82, 0.71, 0.55),
            "gray": (0.7, 0.7, 0.7), "grey": (0.7, 0.7, 0.7), "silver": (0.78, 0.78, 0.8),
            "red": (0.92, 0.26, 0.21), "crimson": (0.86, 0.08, 0.24),
            "maroon": (0.55, 0.15, 0.19), "burgundy": (0.5, 0.13, 0.2),
            "orange": (1, 0.58, 0.16), "rust": (0.72, 0.32, 0.15),
            "yellow": (0.95, 0.82, 0.18), "gold": (0.85, 0.68, 0.2), "mustard": (0.8, 0.65, 0.18),
            "green": (0.3, 0.69, 0.31), "olive": (0.55, 0.56, 0.25),
            "mint": (0.6, 0.9, 0.72), "sage": (0.62, 0.71, 0.55), "forest": (0.18, 0.45, 0.2),
            "teal": (0.15, 0.62, 0.61), "turquoise": (0.25, 0.88, 0.82),
            "cyan": (0.3, 0.8, 0.92), "aqua": (0.3, 0.83, 0.88),
            "blue": (0.3, 0.53, 0.93), "navy": (0.15, 0.2, 0.45), "indigo": (0.37, 0.31, 0.74),
            "purple": (0.61, 0.35, 0.81), "violet": (0.58, 0.34, 0.83),
            "lavender": (0.71, 0.6, 0.87), "plum": (0.56, 0.27, 0.52),
            "pink": (0.95, 0.5, 0.66), "rose": (0.91, 0.45, 0.57), "magenta": (0.9, 0.25, 0.7),
            "brown": (0.58, 0.39, 0.25)
        ]

        let lowered = name.lowercased()
        let match = palette.keys
            .filter { lowered.contains($0) }
            .max { $0.count < $1.count }

        return match.flatMap { palette[$0] }
    }

    // MARK: - Highlight box

    @ViewBuilder
    private func highlightBox(for location: BookLocation, displayRect dr: CGRect) -> some View {
        let padded = paddedLocation(location)
        let rect = overlayRect(for: padded, displayRect: dr)

        ZStack {
            Rectangle()
                .fill(Color.white.opacity(0.12))

            Rectangle()
                .strokeBorder(Color.white, lineWidth: 3)
        }
        .frame(width: rect.width, height: rect.height)
        .position(x: rect.midX, y: rect.midY)
    }

    // Expand the location outward so the box generously contains the spine.
    private func paddedLocation(_ loc: BookLocation) -> BookLocation {
        let padX = max((loc.xMax - loc.xMin) * 0.05, 0.01)
        let padY = max((loc.yMax - loc.yMin) * 0.05, 0.01)
        return BookLocation(
            xMin: max(0, loc.xMin - padX),
            yMin: max(0, loc.yMin - padY),
            xMax: min(1, loc.xMax + padX),
            yMax: min(1, loc.yMax + padY)
        )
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
        return "\(h) of the \(v) shelf"
    }
}

#Preview {
    NavigationStack {
        ShelfImageView(shelf: Shelf(imageData: Data()))
    }
}
