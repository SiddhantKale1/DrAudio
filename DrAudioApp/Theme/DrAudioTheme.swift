import SwiftUI

enum DrAudioTheme {
    static let canvas = Color(hex: "080A10")
    static let surface = Color(hex: "111522")
    static let surfaceElevated = Color(hex: "181E30")
    static let panel = Color(hex: "1E263D")
    static let border = Color(hex: "2A3352")
    static let textPrimary = Color(hex: "F8FAFC")
    static let textSecondary = Color(hex: "94A3B8")

    static let recordRed = Color(hex: "FF3B5C")
    static let playGreen = Color(hex: "10E58A")
    static let indigo = Color(hex: "6D5DF6")
    static let amber = Color(hex: "F59E0B")
    static let soloYellow = Color(hex: "FACC15")
    static let muteCyan = Color(hex: "38BDF8")

    static let heroGradient = LinearGradient(
        colors: [Color(hex: "2B1E5C"), Color(hex: "141B33")],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let trackColors: [String] = [
        "FF3B5C", "F59E0B", "10E58A", "38BDF8",
        "6D5DF6", "A855F7", "EC4899", "84CC16"
    ]
}

extension Color {
    init(hex: String) {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: clean).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }
}
