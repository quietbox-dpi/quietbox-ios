import Foundation

/// Port of the desktop app's palette.rs. No SwiftUI here: `make test` runs this on the host.
enum Accent {
    static let fallback: UInt32 = 0x9BD48A
    static let base: UInt32 = 0x80D4C8
    static let presets: [(rgb: UInt32, tr: String, en: String, ru: String)] = [
        (fallback, "Yeşil", "Green", "Зелёный"), (base, "Turkuaz", "Turquoise", "Бирюзовый"),
        (0x8AB4F8, "Mavi", "Blue", "Синий"), (0xB9A7F2, "Mor", "Purple", "Фиолетовый"),
        (0xF2A7C3, "Pembe", "Pink", "Розовый"), (0xF0A98A, "Turuncu", "Orange", "Оранжевый"),
        (0xE6C675, "Sarı", "Yellow", "Жёлтый"),
    ]

    /// `#RRGGBB`, with or without the `#`.
    static func parse(_ s: String) -> UInt32? {
        let h = s.trimmingCharacters(in: .whitespaces).drop { $0 == "#" }
        return h.count == 6 && h.allSatisfy(\.isHexDigit) ? UInt32(h, radix: 16) : nil
    }

    static func hex(_ rgb: UInt32) -> String { String(format: "#%06X", rgb) }

    /// A colour of the designed scheme with the hue and saturation of `seed`. Luminance stays, so text is readable with any seed.
    static func shift(_ rgb: UInt32, seed: UInt32) -> UInt32 {
        let (from, to, old) = (hsl(base), hsl(seed), hsl(rgb))
        let h = mod(old.h + to.h - from.h, 360), s = min(old.s * to.s / from.s, 1)
        let target = luminance(channels(rgb))
        var low = 0.0, high = 1.0
        for _ in 0..<20 {
            let l = (low + high) / 2
            if luminance(fromHSL(h, s, l)) < target { low = l } else { high = l }
        }
        return fromHSL(h, s, high).reduce(0) { $0 << 8 | UInt32(($1 * 255).rounded()) }
    }

    /// Relative luminance (WCAG), which decides the contrast.
    static func luminance(_ rgb: [Double]) -> Double {
        let c = rgb.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
    }

    /// Channels 0..1.
    static func channels(_ rgb: UInt32) -> [Double] {
        [rgb >> 16, rgb >> 8, rgb].map { Double($0 & 0xFF) / 255 }
    }

    private static func mod(_ a: Double, _ b: Double) -> Double { a - b * (a / b).rounded(.down) }

    /// Hue 0..360, saturation and lightness 0..1.
    private static func hsl(_ rgb: UInt32) -> (h: Double, s: Double, l: Double) {
        let c = channels(rgb), (r, g, b) = (c[0], c[1], c[2])
        let top = max(r, g, b), bottom = min(r, g, b)
        let l = (top + bottom) / 2, d = top - bottom
        if d == 0 { return (0, 0, l) }
        let h = top == r ? mod((g - b) / d, 6) : top == g ? (b - r) / d + 2 : (r - g) / d + 4
        return (h * 60, d / (1 - abs(2 * l - 1)), l)
    }

    private static func fromHSL(_ h: Double, _ s: Double, _ l: Double) -> [Double] {
        let a = s * min(l, 1 - l)
        return [0.0, 8, 4].map { n in
            let k = mod(n + h / 30, 12)
            return l - a * max(-1, min(k - 3, 9 - k, 1))
        }
    }
}
