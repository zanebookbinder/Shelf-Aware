import SwiftUI
import SwiftData
import UIKit

func applyColorScheme(_ preference: String) {
    let style: UIUserInterfaceStyle = preference == "light" ? .light : preference == "dark" ? .dark : .unspecified
    UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap { $0.windows }
        .forEach { $0.overrideUserInterfaceStyle = style }
}

@main
struct ShelfAwareApp: App {
    @AppStorage("colorScheme") private var colorSchemePreference: String = "system"

    var body: some Scene {
        WindowGroup {
            RootView()
                .onAppear { applyColorScheme(colorSchemePreference) }
        }
        .modelContainer(for: [Shelf.self, Book.self])
    }
}
