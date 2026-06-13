import Foundation
import UIKit
import Vision

/// Snaps coarse book locations to precise spine positions by running on-device
/// OCR over the shelf photo and matching each book's title/author words to the
/// recognized text.
///
/// Claude reads spine titles reliably but its pixel-position estimates are
/// coarse (often a full spine off). Vision OCR is the opposite: it can't tell
/// which book is which, but its bounding boxes are pixel-accurate. Combining
/// them gives correct "Locate on Shelf" boxes.
struct SpineLocatorService {

    struct Query {
        let title: String
        let author: String?
        let xCenterHint: Double   // normalized 0–1, from the coarse estimate
        let yMin: Double          // normalized vertical band of the spine
        let yMax: Double
    }

    private struct Observation {
        let tokens: Set<String>
        let rect: CGRect          // normalized, top-left origin, original orientation
    }

    /// One refined location per query; nil where no confident OCR match exists
    /// (caller should fall back to its coarse location).
    static func refineLocations(for queries: [Query], in image: UIImage) async -> [BookLocation?] {
        let observations = await Task.detached(priority: .userInitiated) {
            recognizeText(in: image)
        }.value
        guard !observations.isEmpty else { return queries.map { _ in nil } }
        return queries.map { match($0, in: observations) }
    }

    // MARK: - OCR

    /// Runs text recognition three times: as-is for horizontal spine text, and
    /// with 90° orientation hints both ways for vertical spine text (titles
    /// reading top-to-bottom and bottom-to-top). All boxes are mapped back into
    /// the original image's normalized top-left coordinate space.
    private static func recognizeText(in image: UIImage) -> [Observation] {
        guard let cgImage = normalizedImage(image).cgImage else { return [] }

        var all: [Observation] = []
        for orientation in [CGImagePropertyOrientation.up, .right, .left] {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false

            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
            guard (try? handler.perform([request])) != nil else { continue }

            for result in request.results ?? [] {
                guard let candidate = result.topCandidates(1).first,
                      candidate.confidence >= 0.3 else { continue }
                let tokens = Set(tokenize(candidate.string))
                guard !tokens.isEmpty else { continue }
                all.append(Observation(
                    tokens: tokens,
                    rect: originalRect(from: result.boundingBox, orientation: orientation)
                ))
            }
        }
        return all
    }

    /// Vision's boundingBox is bottom-left-origin in the *oriented* (upright)
    /// space. Convert to top-left origin and undo the orientation hint so the
    /// rect is expressed in the raw image's coordinate space.
    private static func originalRect(from boundingBox: CGRect, orientation: CGImagePropertyOrientation) -> CGRect {
        let uMin = boundingBox.minX, uMax = boundingBox.maxX
        let vMin = 1 - boundingBox.maxY, vMax = 1 - boundingBox.minY
        switch orientation {
        case .right:  // upright = raw rotated 90° CW → raw x from upright y, raw y mirrors upright x
            return CGRect(x: vMin, y: 1 - uMax, width: vMax - vMin, height: uMax - uMin)
        case .left:   // upright = raw rotated 90° CCW
            return CGRect(x: 1 - vMax, y: uMin, width: vMax - vMin, height: uMax - uMin)
        default:
            return CGRect(x: uMin, y: vMin, width: uMax - uMin, height: vMax - vMin)
        }
    }

    // MARK: - Matching

    private static let stopwords: Set<String> = [
        "the", "and", "for", "with", "from", "this", "that", "into",
        "your", "you", "are", "was", "his", "her", "its", "had", "has",
        "have", "not", "but", "all", "one", "how", "why", "what", "when"
    ]

    private static func tokenize(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 3 && !stopwords.contains($0) }
    }

    private static func match(_ query: Query, in observations: [Observation]) -> BookLocation? {
        let titleTokens = Set(tokenize(query.title))
        let authorTokens = Set(tokenize(query.author ?? "")).subtracting(titleTokens)
        let allTokens = titleTokens.union(authorTokens)
        guard !allTokens.isEmpty else { return nil }

        // Keep observations sharing at least one word with the title/author,
        // in roughly the right vertical band (handles multi-shelf photos).
        let yLo = query.yMin - 0.15, yHi = query.yMax + 0.15
        let candidates = observations.compactMap { obs -> (rect: CGRect, hits: Set<String>)? in
            let hits = obs.tokens.intersection(allTokens)
            guard !hits.isEmpty, obs.rect.midY >= yLo, obs.rect.midY <= yHi else { return nil }
            return (obs.rect, hits)
        }
        guard !candidates.isEmpty else { return nil }

        // Merge observations on the same spine (nearby x) into clusters.
        // The three OCR passes typically each see the same spine once.
        var clusters: [(rect: CGRect, hits: Set<String>)] = []
        for candidate in candidates.sorted(by: { $0.rect.midX < $1.rect.midX }) {
            if var last = clusters.last, abs(last.rect.midX - candidate.rect.midX) < 0.035 {
                last.rect = last.rect.union(candidate.rect)
                last.hits.formUnion(candidate.hits)
                clusters[clusters.count - 1] = last
            } else {
                clusters.append(candidate)
            }
        }

        // Most distinct matched words wins; title words count double.
        // Proximity to the coarse center hint breaks ties.
        func score(_ cluster: (rect: CGRect, hits: Set<String>)) -> (Double, Double) {
            let s = Double(cluster.hits.intersection(titleTokens).count) * 2
                  + Double(cluster.hits.intersection(authorTokens).count)
            return (s, -abs(cluster.rect.midX - query.xCenterHint))
        }
        let best = clusters.max { score($0) < score($1) }!

        // Accept only matches unlikely to be coincidental shared words.
        let matchedTitle = best.hits.intersection(titleTokens)
        let isStrong = matchedTitle.count >= 2
            || (!titleTokens.isEmpty && matchedTitle.count == titleTokens.count)
            || matchedTitle.contains { $0.count >= 6 }
        let isPlausibleWeak = !best.hits.isEmpty
            && clusters.count == 1
            && abs(best.rect.midX - query.xCenterHint) <= 0.12
        guard isStrong || isPlausibleWeak else { return nil }

        // The matched rect hugs the text; pad outward to roughly cover the
        // spine. Cap the pad so wide horizontal text doesn't bleed into
        // neighboring spines.
        let pad = min(max(best.rect.width * 0.5, 0.006), 0.015)
        var xMin = best.rect.minX - pad
        var xMax = best.rect.maxX + pad
        if xMax - xMin < 0.02 {
            let mid = (xMin + xMax) / 2
            xMin = mid - 0.01
            xMax = mid + 0.01
        }

        return BookLocation(
            xMin: max(0, xMin),
            yMin: max(0, min(query.yMin, best.rect.minY)),
            xMax: min(1, xMax),
            yMax: min(1, max(query.yMax, best.rect.maxY))
        )
    }
}
