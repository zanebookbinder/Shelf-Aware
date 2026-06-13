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
    var hardcoverSlug: String?
    var moods: [String] = []
    var seriesName: String?
    var claudePickRank: Int?   // Claude's recommendation rank (1 = top pick)
    // BookLocation is Codable; stored as a transformable attribute via SwiftData
    var locationXMin: Double?
    var locationYMin: Double?
    var locationXMax: Double?
    var locationYMax: Double?
    var spineColor: String?
    var textColor: String?
    var shelfID: UUID
    @Relationship(inverse: \Shelf.books) var shelf: Shelf?
    var createdAt: Date
    var isSaved: Bool = false
    // When metadata backfill last re-queried the book APIs for this book's
    // missing fields. Throttles retries for books no source has data for.
    var backfillAttemptedAt: Date?
    // Google Books hands out thumbnail URLs that serve a fake "image not
    // available" JPEG for coverless volumes. True once this book's stored
    // cover has been checked (and replaced if fake).
    var coverVerified: Bool = false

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
        hardcoverSlug: String? = nil,
        moods: [String] = [],
        seriesName: String? = nil,
        claudePickRank: Int? = nil,
        location: BookLocation? = nil,
        spineColor: String? = nil,
        textColor: String? = nil,
        shelfID: UUID,
        createdAt: Date = Date(),
        isSaved: Bool = false,
        coverVerified: Bool = false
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
        self.hardcoverSlug = hardcoverSlug
        self.moods = moods
        self.seriesName = seriesName
        self.claudePickRank = claudePickRank
        self.spineColor = spineColor
        self.textColor = textColor
        self.shelfID = shelfID
        self.createdAt = createdAt
        self.isSaved = isSaved
        self.coverVerified = coverVerified

        // Flatten BookLocation into scalar fields
        self.locationXMin = location?.xMin
        self.locationYMin = location?.yMin
        self.locationXMax = location?.xMax
        self.locationYMax = location?.yMax
    }
}
