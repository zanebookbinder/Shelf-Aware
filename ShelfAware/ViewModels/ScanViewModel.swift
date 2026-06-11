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

        // 3. Build SwiftData objects
        let shelfID = UUID()

        // Normalize orientation so image.size == CGImage pixel dimensions.
        // This ensures overlay coordinates from Claude map correctly when displayed.
        let storedImage = normalizedImage(image)

        guard let imageData = storedImage.jpegData(compressionQuality: 0.85) else {
            state = .failed(.imageProcessingFailed)
            return
        }

        let thumbnailData = makeThumbnail(from: storedImage, maxSide: 300)

        let shelf = Shelf(
            capturedAt:    Date(),
            imageData:     imageData,
            thumbnailData: thumbnailData
        )

        var books: [Book] = []
        for (index, meta) in metadataList.enumerated() {
            let claudeResult = index < claudeResults.count ? claudeResults[index] : nil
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
                location:      claudeResult?.location,
                shelfID:       shelfID,
                createdAt:     Date()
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
