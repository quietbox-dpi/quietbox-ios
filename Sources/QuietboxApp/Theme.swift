import SwiftUI

/// The dark or light tonal scheme of the desktop app, in the user's accent colour.
struct Palette {
    let primary: Color
    let onPrimary: Color
    let primaryContainer: Color
    let onPrimaryContainer: Color
    let secondaryContainer: Color
    let onSecondaryContainer: Color
    let tertiaryContainer: Color
    let onTertiaryContainer: Color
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
    let error: Color
    let errorContainer: Color
    let onErrorContainer: Color
    let warn: Color

    init(accent: String?, light: Bool) {
        let seed = accent.flatMap(Accent.parse) ?? Accent.fallback
        func shift(_ dark: UInt32, _ onLight: UInt32) -> Color { Color(hex: Accent.shift(light ? onLight : dark, seed: seed)) }
        error = Color(hex: light ? 0xBA1A1A : 0xFFB4AB)
        errorContainer = Color(hex: light ? 0xFFDAD6 : 0x93000A)
        onErrorContainer = Color(hex: light ? 0x410002 : 0xFFDAD6)
        warn = Color(hex: light ? 0x8C5A00 : 0xF3C669)
        primary = shift(0x80D4C8, 0x006B60)
        onPrimary = shift(0x0A3731, 0xFFFFFF)
        primaryContainer = shift(0x264C46, 0x9CF1E4)
        onPrimaryContainer = shift(0x9CF1E4, 0x00201C)
        secondaryContainer = shift(0x334B47, 0xCCE8E3)
        onSecondaryContainer = shift(0xCCE8E3, 0x05201C)
        tertiaryContainer = shift(0x2D4A61, 0xCCE5FF)
        onTertiaryContainer = shift(0xCCE5FF, 0x001E31)
        surface = shift(0x0E1513, 0xF5FBF8)
        surfaceContainerLow = shift(0x161D1C, 0xEFF5F2)
        surfaceContainer = shift(0x1A2120, 0xE9EFED)
        surfaceContainerHigh = shift(0x252B2A, 0xE3EAE7)
        surfaceContainerHighest = shift(0x303635, 0xDDE4E1)
        onSurface = shift(0xDDE4E1, 0x171D1C)
        onSurfaceVariant = shift(0xBEC9C6, 0x3F4947)
        outline = shift(0x899390, 0x6F7977)
        outlineVariant = shift(0x3F4947, 0xBEC9C6)
    }
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = Palette(accent: nil, light: false)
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
    static let press = Animation.spring(response: 0.16, dampingFraction: 0.5)
    static let effects = Animation.spring(response: 0.16, dampingFraction: 1)
    /// Past the target and back, as on the website.
    static func overshoot(_ duration: Double) -> Animation { .timingCurve(0.34, 1.48, 0.64, 1, duration: duration) }
}

/// The Material type scale. Sizes follow the text size set in iOS.
extension Font {
    static let headlineMedium = roboto(28, .title, medium: true)
    static let titleLarge = roboto(22, .title2)
    static let titleLargeEmphasized = roboto(22, .title2, medium: true)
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
