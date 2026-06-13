import Foundation
import SwiftData

@Model
class Shelf {
    var id: UUID
    var capturedAt: Date
    var imageData: Data
    @Relationship(deleteRule: .cascade) var books: [Book]
    var thumbnailData: Data?
    // True once book locations have been snapped to OCR'd spine positions.
    // Shelves saved before this feature existed get refined lazily on first
    // "Locate on Shelf" view.
    var locationsRefined: Bool = false

    init(
        id: UUID = UUID(),
        capturedAt: Date = Date(),
        imageData: Data,
        books: [Book] = [],
        thumbnailData: Data? = nil,
        locationsRefined: Bool = false
    ) {
        self.id = id
        self.capturedAt = capturedAt
        self.imageData = imageData
        self.books = books
        self.thumbnailData = thumbnailData
        self.locationsRefined = locationsRefined
    }
}
