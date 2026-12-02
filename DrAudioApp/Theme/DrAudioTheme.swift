import SwiftUI

enum DrAudioTheme {
    static let canvas = Color(hex: "0B0D14")
    static let surface = Color(hex: "131622")
    static let panel = Color(hex: "1C2032")
    static let border = Color(hex: "262B42")
    static let textPrimary = Color(hex: "F8FAFC")
    static let textSecondary = Color(hex: "94A3B8")

    static let recordRed = Color(hex: "EF4444")
    static let playGreen = Color(hex: "22C55E")
    static let indigo = Color(hex: "6366F1")
    static let amber = Color(hex: "F59E0B")
    static let soloYellow = Color(hex: "EAB308")
    static let muteCyan = Color(hex: "38BDF8")

    static let trackColors: [String] = [
        "EF4444", "F59E0B", "22C55E", "38BDF8",
        "6366F1", "A855F7", "EC4899", "84CC16"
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
