import SwiftUI
import UIKit

extension Color {
    static let shelfCream  = Color(light: "#F0FAF8", dark: "#0C3D3B")
    static let shelfBrown  = Color(light: "#0C4A47", dark: "#A8D8D5")
    static let shelfTeal   = Color(light: "#1A8B88", dark: "#3EC9C5")
    static let shelfGold   = Color(light: "#3DD68C", dark: "#3DD68C")
    /// Card / row surface that sits on shelfCream.
    static let shelfCard   = Color(light: "#FFFFFF", dark: "#0F4E4B")

    // Logo spine colors matching the icon's teal book spines.
    static let shelfSpine1 = Color(hex: "#176E6C")
    static let shelfSpine2 = Color(hex: "#1FA8A5")
    static let shelfSpine3 = Color(hex: "#0C4A47")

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
