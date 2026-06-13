import Foundation
import SwiftData
import UIKit

@MainActor
class ScanViewModel: ObservableObject {

    enum ScanState {
        case idle
        case imageSelected(UIImage)
        case analyzing
        case enriching(Int, Int) // (completed, total)
        case complete(Shelf)
        case failed(AppError)
    }

    @Published var state: ScanState = .idle
    @Published var selectedImage: UIImage?

    func analyze(image: UIImage, modelContext: ModelContext) async {
        selectedImage = image
        state = .analyzing

        // 1. Call Claude Vision
        let claudeResults: [ClaudeBookResult]
        do {
            claudeResults = try await ClaudeVisionService.shared.identifyBooks(in: image)
        } catch let err as AppError {
            state = .failed(err)
            return
        } catch {
            state = .failed(.visionFailed(error.localizedDescription))
            return
        }

        guard !claudeResults.isEmpty else {
            state = .failed(.noBooksDetected)
            return
        }

        let total = claudeResults.count
        state = .enriching(0, total)

        // Normalize orientation so image.size == CGImage pixel dimensions.
        // This ensures overlay coordinates map correctly when displayed.
        let storedImage = normalizedImage(image)

        // Claude reads titles reliably but its position estimates are coarse —
        // snap each box to the spine's actual OCR'd text position. Runs
        // concurrently with the Google Books enrichment below.
        async let refinedLocations = SpineLocatorService.refineLocations(
            for: claudeResults.map { cr in
                SpineLocatorService.Query(
                    title: cr.title ?? "",
                    author: cr.author,
                    xCenterHint: Double(cr.xCenter) / 100.0,
                    yMin: cr.yMin,
                    yMax: cr.yMax
                )
            },
            in: storedImage
        )

        // 2. Enrich with Google Books
        let metadataList: [GoogleBooksMetadata]
        do {
            metadataList = try await GoogleBooksService.shared.enrichBooks(claudeResults) { [weak self] completed in
                Task { @MainActor [weak self] in
                    self?.state = .enriching(completed, total)
                }
            }
        } catch let err as AppError {
            state = .failed(err)
            return
        } catch {
            state = .failed(.visionFailed(error.localizedDescription))
            return
        }

        let snappedLocations = await refinedLocations

        // 3. Build SwiftData objects
        let shelfID = UUID()

        guard let imageData = storedImage.jpegData(compressionQuality: 0.85) else {
            state = .failed(.imageProcessingFailed)
            return
        }

        let thumbnailData = makeThumbnail(from: storedImage, maxSide: 300)

        let shelf = Shelf(
            capturedAt:    Date(),
            imageData:     imageData,
            thumbnailData: thumbnailData,
            locationsRefined: true
        )

        // Prefer the OCR-snapped location. Fall back to a box around Claude's
        // center estimate, bounded by midpoints to adjacent centers and capped
        // in width so an end-of-row book doesn't stretch to the image edge.
        let centers = claudeResults.map { Double($0.xCenter) / 100.0 }

        var books: [Book] = []
        for (index, meta) in metadataList.enumerated() {
            let location: BookLocation?
            if index < claudeResults.count {
                if let snapped = snappedLocations[index] {
                    location = snapped
                } else {
                    let cr = claudeResults[index]
                    let center = centers[index]
                    let leftEdge  = max(index == 0                       ? 0.0 : (centers[index - 1] + center) / 2.0, center - 0.05)
                    let rightEdge = min(index == claudeResults.count - 1 ? 1.0 : (center + centers[index + 1]) / 2.0, center + 0.05)
                    location = BookLocation(xMin: leftEdge, yMin: cr.yMin, xMax: rightEdge, yMax: cr.yMax)
                }
            } else {
                location = nil
            }

            let claudeEntry = index < claudeResults.count ? claudeResults[index] : nil
            let book = Book(
                title:         meta.title,
                author:        meta.author,
                isbn:          meta.isbn,
                coverImageURL: meta.coverImageURL,
                summary:       meta.summary,
                genres:        meta.genres,
                averageRating: meta.averageRating,
                ratingsCount:  meta.ratingsCount,
                pageCount:     meta.pageCount,
                publishedDate: meta.publishedDate,
                googleBooksID: meta.googleBooksID,
                hardcoverSlug: meta.hardcoverSlug,
                moods:         meta.moods,
                seriesName:    meta.seriesName,
                claudePickRank: claudeEntry?.pickRank,
                location:      location,
                spineColor:    claudeEntry?.spineColor,
                textColor:     claudeEntry?.textColor,
                shelfID:       shelfID,
                createdAt:     Date(),
                coverVerified: true  // enrichment already screens fake covers
            )
            books.append(book)
        }

        shelf.books = books

        modelContext.insert(shelf)
        do {
            try modelContext.save()
        } catch {
            state = .failed(.visionFailed("Failed to save: \(error.localizedDescription)"))
            return
        }

        state = .complete(shelf)
    }

    func reset() {
        state = .idle
        selectedImage = nil
    }

    // MARK: - Helpers

    private func makeThumbnail(from image: UIImage, maxSide: CGFloat) -> Data? {
        let size = image.size
        let scale = min(maxSide / size.width, maxSide / size.height)
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let thumb = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
        return thumb.jpegData(compressionQuality: 0.7)
    }
}
