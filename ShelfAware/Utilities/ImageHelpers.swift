import UIKit

/// Returns a copy of the image with orientation baked into the pixel data (.up orientation,
/// no EXIF rotation). This guarantees image.size == CGImage pixel dimensions, which is
/// required for normalized overlay coordinates to map correctly onto the displayed image.
func normalizedImage(_ image: UIImage) -> UIImage {
    guard image.imageOrientation != .up,
          let cgImage = image.cgImage else { return image }
    // Use scale=1 so logical size == pixel count
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
    return renderer.image { _ in
        image.draw(in: CGRect(origin: .zero, size: image.size))
    }
    _ = cgImage // suppress warning
}

/// Prepare a UIImage for the Claude Vision API.
/// - Normalizes orientation so pixel layout matches visual layout.
/// - Scales so the longest dimension is ≤ 1568 px.
/// - Uses scale=1.0 renderer so JPEG pixel dimensions equal the logical newSize exactly,
///   matching the aspect ratio of the stored image used for overlay calculation.
/// - JPEG-encodes at quality 0.82, then reduces in 0.1 steps until ≤ 1.5 MB.
func prepareForClaude(_ image: UIImage) -> (data: Data, mediaType: String) {
    let normalized = normalizedImage(image)
    let maxSide: CGFloat = 1568
    let size = normalized.size

    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0  // 1:1 logical-to-pixel; prevents 2×/3× dimension inflation

    let scaledImage: UIImage
    if size.width > maxSide || size.height > maxSide {
        let scaleFactor = maxSide / max(size.width, size.height)
        let newSize = CGSize(width: floor(size.width * scaleFactor),
                             height: floor(size.height * scaleFactor))
        let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
        scaledImage = renderer.image { _ in
            normalized.draw(in: CGRect(origin: .zero, size: newSize))
        }
    } else {
        scaledImage = normalized
    }

    var quality: CGFloat = 0.82
    let maxBytes = 1_500_000
    var data = scaledImage.jpegData(compressionQuality: quality) ?? Data()

    while data.count > maxBytes && quality > 0.1 {
        quality -= 0.1
        data = scaledImage.jpegData(compressionQuality: quality) ?? data
    }

    return (data, "image/jpeg")
}
