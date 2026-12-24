import SwiftUI

/// The dark tonal scheme the desktop app derives from its default accent.
enum Palette {
    static let primary = Color(hex: 0x9BD48A)
    static let onPrimary = Color(hex: 0x16380C)
    static let primaryContainer = Color(hex: 0x314C28)
    static let onPrimaryContainer = Color(hex: 0xBAF0A9)
    static let surface = Color(hex: 0x11150E)
    static let surfaceContainer = Color(hex: 0x1C211A)
    static let onSurface = Color(hex: 0xE0E3DD)
    static let onSurfaceVariant = Color(hex: 0xC2C9BE)
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
