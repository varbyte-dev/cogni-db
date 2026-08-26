import SwiftUI

extension Color {
    /// Create a Color from a hex string like "#3689E6" or "3689E6".
    init(hex: String) {
        let trimmed = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")).uppercased()
        var value: UInt64 = 0
        Scanner(string: trimmed).scanHexInt64(&value)
        let r, g, b, a: Double
        switch trimmed.count {
        case 6:
            r = Double((value & 0xFF0000) >> 16) / 255
            g = Double((value & 0x00FF00) >> 8) / 255
            b = Double(value & 0x0000FF) / 255
            a = 1
        case 8:
            r = Double((value & 0xFF000000) >> 24) / 255
            g = Double((value & 0x00FF0000) >> 16) / 255
            b = Double((value & 0x0000FF00) >> 8) / 255
            a = Double(value & 0x000000FF) / 255
        default:
            r = 0.21; g = 0.54; b = 0.90; a = 1 // fallback: elementary blue
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    /// Convert to a "#RRGGBB" hex string.
    func toHex() -> String {
        let native = NSColor(self).usingColorSpace(.sRGB) ?? NSColor.systemBlue
        let r = Int(round(native.redComponent * 255))
        let g = Int(round(native.greenComponent * 255))
        let b = Int(round(native.blueComponent * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
