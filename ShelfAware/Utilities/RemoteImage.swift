import SwiftUI
import UIKit

/// Drop-in replacement for AsyncImage that retries transient failures and
/// caches successful loads in memory.
///
/// AsyncImage gives up permanently after a single failed request. A results
/// page fires 15–20 simultaneous cover requests at Google Books, which
/// throttles or drops some of them — those rows showed placeholders forever
/// even though the same URL loaded fine moments later in the detail view.
struct RemoteImage<Content: View, Placeholder: View>: View {
    let urlString: String?
    @ViewBuilder var content: (Image) -> Content
    @ViewBuilder var placeholder: () -> Placeholder

    private static var cache: NSCache<NSString, UIImage> { RemoteImageCache.shared }

    @State private var loadedImage: UIImage?

    var body: some View {
        Group {
            if let loadedImage {
                content(Image(uiImage: loadedImage))
            } else {
                placeholder()
            }
        }
        // task(id:) also re-runs when a lazy list row scrolls back on screen,
        // so loads cancelled mid-scroll get another chance automatically.
        .task(id: urlString) { await load() }
    }

    private func load() async {
        guard let urlString, let url = URL(string: urlString) else { return }

        if let cached = Self.cache.object(forKey: urlString as NSString) {
            loadedImage = cached
            return
        }

        for attempt in 1...3 {
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                if let http = response as? HTTPURLResponse,
                   !(200...299).contains(http.statusCode) {
                    throw URLError(.badServerResponse)
                }
                // Non-image payload won't improve on retry; keep the placeholder.
                guard let image = UIImage(data: data) else { return }
                Self.cache.setObject(image, forKey: urlString as NSString)
                loadedImage = image
                return
            } catch is CancellationError {
                return
            } catch {
                if (error as? URLError)?.code == .cancelled { return }
                // Backoff before retrying a throttled/dropped request.
                try? await Task.sleep(nanoseconds: UInt64(attempt) * 500_000_000)
                if Task.isCancelled { return }
            }
        }
    }
}

enum RemoteImageCache {
    static let shared: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 200
        return cache
    }()
}
