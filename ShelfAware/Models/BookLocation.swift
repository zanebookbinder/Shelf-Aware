import CoreGraphics
import Foundation

/// Normalized (0–1) bounding box for a book spine within a shelf image.
struct BookLocation: Codable {
    var xMin: Double
    var yMin: Double
    var xMax: Double
    var yMax: Double

    /// Convert to a CGRect in the coordinate space of `imageSize`.
    func cgRect(in imageSize: CGSize) -> CGRect {
        let x      = xMin * imageSize.width
        let y      = yMin * imageSize.height
        let width  = (xMax - xMin) * imageSize.width
        let height = (yMax - yMin) * imageSize.height
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
