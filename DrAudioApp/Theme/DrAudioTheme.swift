import SwiftUI

enum DrAudioTheme {
    // Minimal dark studio design system
    static let canvas = Color(hex: "101116")
    static let surface = Color(hex: "1B1C24")
    static let surfaceElevated = Color(hex: "232530")
    static let panel = Color(hex: "252734")
    static let border = Color(hex: "2E3140")
    static let textPrimary = Color(hex: "F4F4F5")
    static let textSecondary = Color(hex: "A1A1AA")

    static let indigo = Color(hex: "A78BFA")      // Electric purple primary accent
    static let muteCyan = Color(hex: "67E8F9")    // Cyan secondary accent
    static let playGreen = Color(hex: "22C55E")
    static let recordRed = Color(hex: "EF4444")
    static let amber = Color(hex: "F59E0B")
    static let soloYellow = Color(hex: "FACC15")

    static let heroGradient = LinearGradient(
        colors: [Color(hex: "1B1C24"), Color(hex: "171821")],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let trackColors: [String] = [
        "A78BFA", "67E8F9", "22C55E", "F59E0B",
        "EF4444", "F472B6", "38BDF8", "A3E635"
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
