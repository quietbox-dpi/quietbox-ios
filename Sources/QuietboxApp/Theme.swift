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
    let outline: Color
    let outlineVariant: Color
    // Material keeps these the same for every accent
    static let error = Color(hex: 0xF2B8B5)
    static let errorContainer = Color(hex: 0x8C1D18)
    static let onErrorContainer = Color(hex: 0xF9DEDC)
    static let warn = Color(hex: 0xE8C37B)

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
        outline = shift(0x899390)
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
    /// Material's large and extra small corners: outside a list, and between its items.
    static let outerRadius: CGFloat = 20
    static let innerRadius: CGFloat = 4
    /// A readable column on iPad.
    static let column: CGFloat = 640
}

/// Material's spring tokens; response is 2π/√stiffness. "Spatial" ones may overshoot, "effects" (colour) do not.
enum Motion {
    static let spatial = Animation.spring(response: 0.32, dampingFraction: 0.8)
    static let fastSpatial = Animation.spring(response: 0.22, dampingFraction: 0.6)
    static let effects = Animation.spring(response: 0.16, dampingFraction: 1)
}

/// The Material type scale. Sizes follow the text size set in iOS.
extension Font {
    static let headlineMedium = roboto(28, .title)
    static let titleLarge = roboto(22, .title2)
    static let titleMedium = roboto(16, .headline, medium: true)
    static let bodyLarge = roboto(16, .body)
    static let bodyMedium = roboto(14, .subheadline)
    static let bodySmall = roboto(12, .caption)
    static let labelLarge = roboto(14, .subheadline, medium: true)
    static let labelMedium = roboto(12, .caption, medium: true)

    private static func roboto(_ size: CGFloat, _ style: TextStyle, medium: Bool = false) -> Font {
        .custom(medium ? "Roboto-Medium" : "Roboto-Regular", size: size, relativeTo: style)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
