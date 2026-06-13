import SwiftUI
import UIKit

extension Color {
    // Adaptive palette: warm light theme, warm near-black dark theme.
    static let shelfCream  = Color(light: "#F5F0E8", dark: "#1B1813")
    static let shelfBrown  = Color(light: "#5C3D2E", dark: "#D9C2B0")
    static let shelfTeal   = Color(light: "#2E7D7B", dark: "#4FB3B0")
    static let shelfGold   = Color(light: "#D4A843", dark: "#E2BC5E")
    /// Card / row surface that sits on shelfCream.
    static let shelfCard   = Color(light: "#FFFFFF", dark: "#272220")

    // Logo spine colors render on both themes as-is.
    static let shelfSpine1 = Color(hex: "#C0392B")
    static let shelfSpine2 = Color(hex: "#2E7D7B")
    static let shelfSpine3 = Color(hex: "#D4A843")

    /// Resolves to a different fixed color per interface style.
    init(light: String, dark: String) {
        self.init(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }

    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255,
                            (int >> 8) * 17,
                            (int >> 4 & 0xF) * 17,
                            (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255,
                            int >> 16,
                            int >> 8 & 0xFF,
                            int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24,
                            int >> 16 & 0xFF,
                            int >> 8 & 0xFF,
                            int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red:     Double(r) / 255,
            green:   Double(g) / 255,
            blue:    Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
