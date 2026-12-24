import SwiftUI

/// The dark tonal scheme of the desktop app, in the user's accent colour.
struct Palette {
    let primary: Color
    let onPrimary: Color
    let primaryContainer: Color
    let onPrimaryContainer: Color
    let secondaryContainer: Color
    let onSecondaryContainer: Color
    let surface: Color
    let surfaceContainerLow: Color
    let surfaceContainer: Color
    let surfaceContainerHigh: Color
    let surfaceContainerHighest: Color
    let onSurface: Color
    let onSurfaceVariant: Color
    let outlineVariant: Color
    // Material keeps these the same for every accent
    static let error = Color(hex: 0xF2B8B5)
    static let errorContainer = Color(hex: 0x8C1D18)
    static let onErrorContainer = Color(hex: 0xF9DEDC)

    init(accent: String?) {
        let seed = accent.flatMap(Accent.parse) ?? Accent.fallback
        func shift(_ rgb: UInt32) -> Color { Color(hex: Accent.shift(rgb, seed: seed)) }
        primary = shift(0x80D4C8)
        onPrimary = shift(0x0A3731)
        primaryContainer = shift(0x264C46)
        onPrimaryContainer = shift(0x9CF1E4)
        secondaryContainer = shift(0x334B47)
        onSecondaryContainer = shift(0xCCE8E3)
        surface = shift(0x0E1513)
        surfaceContainerLow = shift(0x161D1C)
        surfaceContainer = shift(0x1A2120)
        surfaceContainerHigh = shift(0x252B2A)
        surfaceContainerHighest = shift(0x303635)
        onSurface = shift(0xDDE4E1)
        onSurfaceVariant = shift(0xBEC9C6)
        outlineVariant = shift(0x3F4947)
    }
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = Palette(accent: nil)
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

enum Metrics {
    static let margin: CGFloat = 16
    static let cardRadius: CGFloat = 20
    static let fieldRadius: CGFloat = 12
}

struct CapsuleButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.palette) private var palette
    var background = Color.clear
    let foreground: Color
    var fullWidth = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(fullWidth ? .headline : .subheadline.weight(.medium))
            .padding(.horizontal, 16)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: fullWidth ? 52 : 44)
            .foregroundColor(enabled ? foreground : palette.onSurface.opacity(0.38))
            .background(enabled || background == .clear ? background : palette.onSurface.opacity(0.12))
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
