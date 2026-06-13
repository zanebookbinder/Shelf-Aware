import Foundation
import SwiftData

/// Re-runs metadata enrichment for already-saved books missing key fields
/// (cover, summary, rating, genres, page count).
///
/// Enrichment normally happens once, at scan time, and is persisted forever —
/// so books scanned when Google Books came up short (or before the Open
/// Library fallback existed) were stored with permanent gaps. This pass gives
/// them another chance whenever they're viewed, without re-scanning.
@MainActor
enum MetadataBackfillService {

    static func backfill(_ books: [Book], in modelContext: ModelContext) async {
        let candidates = books.filter { needsBackfill($0) }
        guard !candidates.isEmpty else { return }

        for book in candidates {
            book.backfillAttemptedAt = Date()

            // One-time screening of stored Google covers: the search API hands
            // out thumbnail URLs that serve a fake "image not available" JPEG
            // for coverless volumes. Clear fakes so the refetch below can
            // replace them (typically from Open Library). A book is only
            // marked verified on a definitive verdict — download hiccups leave
            // it unverified so the next pass tries again.
            if !book.coverVerified {
                switch await GoogleBooksService.coverVerdict(for: book.coverImageURL) {
                case .fake:
                    book.coverImageURL = nil
                    book.coverVerified = true
                case .real:
                    book.coverVerified = true
                case .unknown:
                    break
                }
            }

            guard let meta = await GoogleBooksService.shared.metadata(
                forTitle: book.title,
                author: book.author.isEmpty ? nil : book.author
            ) else { continue }

            // Fill blanks only — never overwrite data we already have.
            if book.coverImageURL == nil { book.coverImageURL = meta.coverImageURL }
            if book.summary?.isEmpty != false { book.summary = meta.summary }
            if book.genres.isEmpty { book.genres = meta.genres }
            if book.averageRating == nil { book.averageRating = meta.averageRating }
            if book.ratingsCount == nil { book.ratingsCount = meta.ratingsCount }
            if book.pageCount == nil { book.pageCount = meta.pageCount }
            if book.publishedDate == nil { book.publishedDate = meta.publishedDate }
            if book.isbn == nil { book.isbn = meta.isbn }
            if book.googleBooksID == nil { book.googleBooksID = meta.googleBooksID }
            if book.hardcoverSlug == nil { book.hardcoverSlug = meta.hardcoverSlug }
            if book.moods.isEmpty { book.moods = meta.moods }
            if book.seriesName == nil { book.seriesName = meta.seriesName }
        }

        try? modelContext.save()
    }

    private static func needsBackfill(_ book: Book) -> Bool {
        guard !book.title.isEmpty else { return false }  // nothing to search by

        // A stored, never-screened Google cover may be a fake placeholder —
        // check it once regardless of the daily throttle.
        if !book.coverVerified,
           book.coverImageURL?.contains("books.google.com") == true {
            return true
        }

        let hasGaps = book.coverImageURL == nil
            || book.summary?.isEmpty != false
            || book.averageRating == nil
            || book.pageCount == nil
            || book.genres.isEmpty
            || book.moods.isEmpty   // backfills moods/series onto pre-existing scans
        guard hasGaps else { return false }

        // Retry at most once a day, so books no source has data for don't
        // trigger a network sweep on every view.
        if let last = book.backfillAttemptedAt,
           Date().timeIntervalSince(last) < 86_400 {
            return false
        }
        return true
    }
}
