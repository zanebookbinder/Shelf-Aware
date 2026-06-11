import SwiftUI

extension Color {
    static let shelfCream  = Color(hex: "#F5F0E8")
    static let shelfBrown  = Color(hex: "#5C3D2E")
    static let shelfTeal   = Color(hex: "#2E7D7B")
    static let shelfGold   = Color(hex: "#D4A843")
    static let shelfSpine1 = Color(hex: "#C0392B")
    static let shelfSpine2 = Color(hex: "#2E7D7B")
    static let shelfSpine3 = Color(hex: "#D4A843")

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
