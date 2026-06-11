import Foundation
import UIKit

// MARK: - Response Types

struct ClaudeBookResult: Codable {
    let title: String
    let author: String?
    let location: BookLocation?
}

// MARK: - Service

actor ClaudeVisionService {

    static let shared = ClaudeVisionService()

    private let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    private let model    = "claude-opus-4-5"

    private let prompt = """
You are analyzing a photograph of a bookshelf. Identify every visible book spine.

Return ONLY a JSON array with this exact structure (no prose, no markdown fences):

[
  {
    "title": "Exact title as written on spine",
    "author": "Author name if visible, else null",
    "location": {
      "xMin": 0.12,
      "yMin": 0.05,
      "xMax": 0.21,
      "yMax": 0.95
    }
  }
]

Location rules — be as precise as possible:
- Values are normalized 0.0–1.0 relative to full image width/height
- xMin = the LEFT edge of this spine (where it meets the previous book or the wall)
- xMax = the RIGHT edge of this spine (where it meets the next book or empty space)
- Adjacent books must have matching edges: book[i].xMax should equal book[i+1].xMin
- yMin/yMax = top/bottom of the spine text area (typically 0.05–0.95)
- List books in LEFT-TO-RIGHT order as they appear on the shelf
- Each book gets its own entry — do not merge adjacent spines
- Skip spines that are entirely unreadable
- Return [] if no books are legible
"""

    // MARK: - Public API

    func identifyBooks(in image: UIImage) async throws -> [ClaudeBookResult] {
        guard let apiKey = SecretsManager.shared.anthropicAPIKey else {
            throw AppError.noAPIKey
        }

        let (imageData, mediaType) = prepareForClaude(image)
        let base64 = imageData.base64EncodedString()

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 4096,
            "messages": [
                [
                    "role": "user",
                    "content": [
                        [
                            "type": "image",
                            "source": [
                                "type": "base64",
                                "media_type": mediaType,
                                "data": base64
                            ]
                        ],
                        [
                            "type": "text",
                            "text": prompt
                        ]
                    ]
                ]
            ]
        ]

        let requestData = try JSONSerialization.data(withJSONObject: body)

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue(apiKey,          forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01",    forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = requestData
        request.timeoutInterval = 120

        let results = try await performRequest(request, retryOnOverload: true)
        return results
    }

    // MARK: - Private Helpers

    private func performRequest(_ request: URLRequest, retryOnOverload: Bool) async throws -> [ClaudeBookResult] {
        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AppError.visionFailed("Invalid HTTP response")
        }

        // Retry once on 529 Overloaded
        if httpResponse.statusCode == 529 && retryOnOverload {
            try await Task.sleep(nanoseconds: 3_000_000_000) // 3s back-off
            return try await performRequest(request, retryOnOverload: false)
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? "unknown error"
            throw AppError.visionFailed("HTTP \(httpResponse.statusCode): \(body)")
        }

        return try parseClaudeResponse(data)
    }

    private func parseClaudeResponse(_ data: Data) throws -> [ClaudeBookResult] {
        // Top-level Claude response envelope
        struct ClaudeResponse: Decodable {
            struct Content: Decodable {
                let type: String
                let text: String?
            }
            let content: [Content]
        }

        let envelope = try JSONDecoder().decode(ClaudeResponse.self, from: data)

        guard let text = envelope.content.first(where: { $0.type == "text" })?.text else {
            throw AppError.visionFailed("No text content in response")
        }

        let cleaned = stripMarkdownFences(text)

        guard let jsonData = cleaned.data(using: .utf8) else {
            throw AppError.visionFailed("Failed to encode response text as UTF-8")
        }

        let books = try JSONDecoder().decode([ClaudeBookResult].self, from: jsonData)
        return books
    }

    private func stripMarkdownFences(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Remove ```json ... ``` or ``` ... ``` wrappers
        if result.hasPrefix("```") {
            let lines = result.components(separatedBy: "\n")
            let inner = lines.dropFirst().dropLast()
            result = inner.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return result
    }
}
