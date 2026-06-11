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
        }
        .tint(.shelfTeal)
    }
}

#Preview {
    RootView()
        .modelContainer(for: [Shelf.self, Book.self], inMemory: true)
}
