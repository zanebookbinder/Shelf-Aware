import Foundation
import SwiftData

@Model
class Shelf {
    var id: UUID
    var capturedAt: Date
    var imageData: Data
    @Relationship(deleteRule: .cascade) var books: [Book]
    var thumbnailData: Data?

    init(
        id: UUID = UUID(),
        capturedAt: Date = Date(),
        imageData: Data,
        books: [Book] = [],
        thumbnailData: Data? = nil
    ) {
        self.id = id
        self.capturedAt = capturedAt
        self.imageData = imageData
        self.books = books
        self.thumbnailData = thumbnailData
    }
}
