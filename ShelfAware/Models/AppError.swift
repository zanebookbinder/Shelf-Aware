import Foundation

enum AppError: LocalizedError {
    case noAPIKey
    case visionFailed(String)
    case noBooksDetected
    case networkUnavailable
    case imageProcessingFailed

    var errorDescription: String? {
        switch self {
        case .noAPIKey:
            return "API key not found. Please check Secrets.plist."
        case .visionFailed(let message):
            return "Vision analysis failed: \(message)"
        case .noBooksDetected:
            return "No readable book spines were detected in this image."
        case .networkUnavailable:
            return "Network is unavailable. Please check your connection."
        case .imageProcessingFailed:
            return "Failed to process the image."
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .noAPIKey:
            return "Ensure Secrets.plist is included in the app target with the correct keys."
        case .visionFailed:
            return "Try again with a clearer photo of the bookshelf."
        case .noBooksDetected:
            return "Make sure book spines are visible and well-lit."
        case .networkUnavailable:
            return "Connect to the internet and try again."
        case .imageProcessingFailed:
            return "Try selecting the photo again."
        }
    }
}
