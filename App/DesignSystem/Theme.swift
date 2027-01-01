import SwiftUI

extension Color {
    /// Builds an sRGB colour from a 0xRRGGBB literal.
    nonisolated init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }

    /// A light table by day, a darkroom by night.
    nonisolated init(day: UInt32, night: UInt32) {
        // iOS may ask for the colour off the main thread.
        self.init(uiColor: UIColor { @Sendable traits in traits.userInterfaceStyle == .dark ? UIColor(hex: night) : UIColor(hex: day) })
    }
}

extension UIColor {
    nonisolated convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1
        )
    }
}

enum Theme {
    static let ground = Color(day: 0xEEF1F2, night: 0x15100D)
    static let card = Color(day: 0xFFFFFF, night: 0x211915)
    static let line = Color(day: 0xD3D9DB, night: 0x43342C)
    static let ink = Color(day: 0x1C1A19, night: 0xF8F0E6)
    static let soft = Color(day: 0x565C5E, night: 0xBBA99B)
    /// The orange mask of colour negatives by day, lamp amber by night.
    static let accent = Color(day: 0xCC5013, night: 0xF6A52A)
    static let onAccent = Color(day: 0xFFFFFF, night: 0x2A1503)
    static let red = Color(day: 0xC5301C, night: 0xF0523A)
    /// Film itself, and its holes.
    static let film = Color(day: 0x3A2219, night: 0x0C0807)
    static let hole = Color(day: 0xF4F7F8, night: 0x3A2C25)
    static let lightTable = Color(day: 0xFFFFFF, night: 0x211915)
    /// Darkroom lamp; the same by day and night.
    static let lamp = Color(hex: 0xB8331B), lampDeep = Color(hex: 0x5D170D), lampEdge = Color(hex: 0x3C0F09)
    static let lampText = Color(hex: 0xFFE9DC), lampSoft = Color(hex: 0xFFC4B0)
    /// Over pictures.
    static let veil = Color(hex: 0x15100D).opacity(0.8)

    static let pad: CGFloat = 20
}

enum Space {
    static let small: CGFloat = 8, medium: CGFloat = 16, large: CGFloat = 24
}
