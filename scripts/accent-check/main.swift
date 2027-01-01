// Run by `make test`: the same cases as palette.rs in quietbox-desktop.
func shifted(_ rgb: [UInt32], _ seed: UInt32) -> [String] { rgb.map { Accent.hex(Accent.shift($0, seed: seed)) } }

let scheme: [UInt32] = [0x80D4C8, 0x0A3731, 0x264C46, 0x9CF1E4, 0x334B47, 0xCCE8E3, 0x0E1513, 0x161D1C,
                        0x1A2120, 0x252B2A, 0x303635, 0xDDE4E1, 0xBEC9C6, 0x3F4947]
precondition(shifted(scheme, Accent.base) == scheme.map(Accent.hex))
// theme.slint
precondition(shifted(scheme, Accent.fallback) == [
    "#9BD48A", "#16380C", "#314C28", "#BAF0A9", "#3A4B34", "#D5E8CE", "#11150E", "#181D16",
    "#1C211A", "#272B25", "#323630", "#E0E3DD", "#C2C9BE", "#42493F",
], "\(shifted(scheme, Accent.fallback))")

for seed: UInt32 in [0x000000, 0xFFFFFF, 0x0000FF, 0xFFFF00, 0xF2A7C3, 0x400010] {
    for (text, back): (UInt32, UInt32) in [(0x0A3731, 0x80D4C8), (0x9CF1E4, 0x264C46), (0xCCE8E3, 0x334B47), (0xBEC9C6, 0x303635), (0x80D4C8, 0x1A2120), (0xCCE5FF, 0x2D4A61), (0x001E31, 0xCCE5FF)] {
        let l = [text, back].map { Accent.luminance(Accent.channels(Accent.shift($0, seed: seed))) }
        precondition((l.max()! + 0.05) / (l.min()! + 0.05) >= 4.5, "\(Accent.hex(seed))")
    }
}

precondition(Accent.parse(" f2a7c3 ") == 0xF2A7C3 && Accent.parse("#F2A7C3") == 0xF2A7C3)
precondition(["", "#FFF", "#+12345", "nonsense"].allSatisfy { Accent.parse($0) == nil })
print("accent-check: ok")
