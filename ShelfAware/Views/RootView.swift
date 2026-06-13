import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            ScanView()
                .tabItem {
                    Label("Scan", systemImage: "camera.fill")
                }

            HistoryView()
                .tabItem {
                    Label("History", systemImage: "clock")
                }

            SavedView()
                .tabItem {
                    Label("Bookmarked", systemImage: "bookmark.fill")
                }
        }
        .tint(.shelfTeal)
    }
}

#Preview {
    RootView()
        .modelContainer(for: [Shelf.self, Book.self], inMemory: true)
}
