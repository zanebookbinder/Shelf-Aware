import Foundation
import UIKit

// MARK: - Response Types

struct ClaudeBookResult: Codable {
    let title: String?  // nil when the spine's title couldn't be read confidently
    let author: String?
    let xCenter: Int    // 0-100 integer percentage of image width
    let yMin: Double    // normalized 0-1
    let yMax: Double    // normalized 0-1
    let spineColor: String?
    let textColor: String?
    let pickRank: Int?   // Claude's recommendation rank (1 = top pick), nil if not a pick
}

// MARK: - Service

/// Spine identification runs on the ShelfAware backend (Claude via Bedrock).
/// The app sends the downscaled photo and receives the parsed book list —
/// no model prompt or API key lives on the device.
actor ClaudeVisionService {

    static let shared = ClaudeVisionService()

    func identifyBooks(in image: UIImage) async throws -> [ClaudeBookResult] {
        let (imageData, mediaType) = prepareForClaude(image)
        let payload: [String: String] = [
            "image": imageData.base64EncodedString(),
            "mediaType": mediaType,
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)

        let data = try await BackendClient.shared.post("/v1/scan", body: body)

        struct ScanResponse: Decodable { let books: [ClaudeBookResult] }
        let response: ScanResponse
        do {
            response = try JSONDecoder().decode(ScanResponse.self, from: data)
        } catch {
            throw AppError.visionFailed("Unexpected scan response")
        }
        BackendClient.logger.info("scan identified \(response.books.count) books")
        // Ensure results are sorted left-to-right by xCenter
        return response.books.sorted { $0.xCenter < $1.xCenter }
    }
}
