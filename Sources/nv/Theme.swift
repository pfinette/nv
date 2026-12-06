import AppKit
import SwiftUI

// Paper in light mode, graphite in dark mode.
// The one signal is the highlighter on matched letters.

enum Theme {
    static let panel = dyn(0xEFEEE9, 0x1F2023)
    static let panelEdge = dyn(0xE3E2DC, 0x2C2E32)
    static let dimLabel = dyn(0x5C5953, 0x9A978F)
    static let screen = dyn(0xF8F8F5, 0x252629)
    static let screenText = dyn(0x1C1C1B, 0xECEAE4)
    static let screenDim = dyn(0x66645F, 0xA3A4A8)
    static let screenFaint = dyn(0x7A7872, 0x8A8C92)
    static let unlit = dyn(0xE6E5E0, 0x3B3D42)
    static let rowLine = dyn(0xECEBE6, 0x323439)
    static let rowSel = dyn(0xEEEDE8, 0x34363B)
    static let rowHi = dyn(0xE6E5DF, 0x3C3F44)
    static let alarm = dyn(0xB5342B, 0xFF6B5B)

    /// Highlighter yellow behind matched letters. Text on it stays ink.
    static let highlight = dyn(0xFFE45C, 0x6E6114)

    static func din(_ size: CGFloat) -> NSFont {
        NSFont(name: "DINAlternate-Bold", size: size) ?? .systemFont(ofSize: size, weight: .semibold)
    }

    /// OpenMono from the app bundle, by PostScript name so the condensed widths never get picked.
    static func mono(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        let face = weight >= .bold ? "Bold" : weight >= .semibold ? "SemiBold" : weight >= .medium ? "Medium" : "Regular"
        return NSFont(name: "OpenMono-" + face, size: size) ?? .monospacedSystemFont(ofSize: size, weight: weight)
    }

    /// The system font, for everything around the notes.
    static func sans(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        .systemFont(ofSize: size, weight: weight)
    }

    private static func dyn(_ light: UInt32, _ dark: UInt32) -> NSColor {
        NSColor(name: nil) { a in rgb(a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light) }
    }

    private static func rgb(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Color {
    init(_ ns: NSColor) { self.init(nsColor: ns) }
}

extension Font {
    static func din(_ size: CGFloat) -> Font { Font(Theme.din(size)) }
    static func mono(_ size: CGFloat) -> Font { Font(Theme.mono(size)) }
    static func sans(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> Font { Font(Theme.sans(size, weight)) }
}
