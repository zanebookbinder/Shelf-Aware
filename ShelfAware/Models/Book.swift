import Foundation
import SwiftData

@Model
class Book {
    var id: UUID
    var title: String
    var author: String
    var isbn: String?
    var coverImageURL: String?
    var summary: String?
    var genres: [String]
    var averageRating: Double?
    var ratingsCount: Int?
    var pageCount: Int?
    var publishedDate: String?
    var googleBooksID: String?
    // BookLocation is Codable; stored as a transformable attribute via SwiftData
    var locationXMin: Double?
    var locationYMin: Double?
    var locationXMax: Double?
    var locationYMax: Double?
    var shelfID: UUID
    var createdAt: Date

    /// Convenience accessor that reconstructs a BookLocation from stored components.
    var location: BookLocation? {
        get {
            guard let xMin = locationXMin,
                  let yMin = locationYMin,
                  let xMax = locationXMax,
                  let yMax = locationYMax else { return nil }
            return BookLocation(xMin: xMin, yMin: yMin, xMax: xMax, yMax: yMax)
        }
        set {
            locationXMin = newValue?.xMin
            locationYMin = newValue?.yMin
            locationXMax = newValue?.xMax
            locationYMax = newValue?.yMax
        }
    }

    init(
        id: UUID = UUID(),
        title: String,
        author: String,
        isbn: String? = nil,
        coverImageURL: String? = nil,
        summary: String? = nil,
        genres: [String] = [],
        averageRating: Double? = nil,
        ratingsCount: Int? = nil,
        pageCount: Int? = nil,
        publishedDate: String? = nil,
        googleBooksID: String? = nil,
        location: BookLocation? = nil,
        shelfID: UUID,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.isbn = isbn
        self.coverImageURL = coverImageURL
        self.summary = summary
        self.genres = genres
        self.averageRating = averageRating
        self.ratingsCount = ratingsCount
        self.pageCount = pageCount
        self.publishedDate = publishedDate
        self.googleBooksID = googleBooksID
        self.shelfID = shelfID
        self.createdAt = createdAt

        // Flatten BookLocation into scalar fields
        self.locationXMin = location?.xMin
        self.locationYMin = location?.yMin
        self.locationXMax = location?.xMax
        self.locationYMax = location?.yMax
    }
}
