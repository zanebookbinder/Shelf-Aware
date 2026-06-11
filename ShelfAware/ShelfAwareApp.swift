import SwiftUI
import SwiftData

@main
struct ShelfAwareApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: [Shelf.self, Book.self])
    }
}
