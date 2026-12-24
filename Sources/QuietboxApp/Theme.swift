import SwiftUI

/// The dark tonal scheme the desktop app derives from its default accent (theme.slint there).
enum Palette {
    static let primary = Color(hex: 0x9BD48A)
    static let onPrimary = Color(hex: 0x16380C)
    static let primaryContainer = Color(hex: 0x314C28)
    static let onPrimaryContainer = Color(hex: 0xBAF0A9)
    static let secondaryContainer = Color(hex: 0x3A4B34)
    static let onSecondaryContainer = Color(hex: 0xD5E8CE)
    static let surface = Color(hex: 0x11150E)
    static let surfaceContainerLow = Color(hex: 0x181D16)
    static let surfaceContainer = Color(hex: 0x1C211A)
    static let surfaceContainerHigh = Color(hex: 0x272B25)
    static let surfaceContainerHighest = Color(hex: 0x323630)
    static let onSurface = Color(hex: 0xE0E3DD)
    static let onSurfaceVariant = Color(hex: 0xC2C9BE)
    static let outlineVariant = Color(hex: 0x42493F)
    static let error = Color(hex: 0xF2B8B5)
    static let errorContainer = Color(hex: 0x8C1D18)
    static let onErrorContainer = Color(hex: 0xF9DEDC)
}

enum Metrics {
    static let margin: CGFloat = 16
    static let cardRadius: CGFloat = 20
    static let fieldRadius: CGFloat = 12
}

struct CapsuleButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var background = Color.clear
    let foreground: Color
    var fullWidth = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(fullWidth ? .headline : .subheadline.weight(.medium))
            .padding(.horizontal, 16)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: fullWidth ? 52 : 44)
            .foregroundColor(enabled ? foreground : Palette.onSurface.opacity(0.38))
            .background(enabled || background == .clear ? background : Palette.onSurface.opacity(0.12))
            .clipShape(Capsule())
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
