import AppKit
import SwiftUI

// hardware-ui quiet form, after Dodo. One typeface and warm greys around the note.
// The one signal is the highlighter on matched letters.

enum Theme {
    static let body = dyn(0xF3F3F1, 0x2E2E2C)
    /// The tag panel, one step darker than the body.
    static let side = dyn(0xEBEBE7, 0x272725)
    static let ink = dyn(0x222220, 0xDEDDD7)
    static let soft = dyn(0x62625E, 0xA6A59E)
    /// The selected note.
    static let sel = dyn(0xE7E7E3, 0x393936)
    /// Buttons.
    static let key = dyn(0xFFFFFF, 0x3E3E3B)
    static let edge = dyn(0xDDDDD9, 0x4A4A46)
    /// Behind inline code.
    static let quiet = dyn(0xE2E2DD, 0x444441)

    /// Highlighter yellow behind matched letters. Text on it stays ink.
    static let highlight = dyn(0xFFE45C, 0x6E6114)

    /// Akkurat is a paid font, so the repo can't carry it. Macs without it get the system font.
    static let akkurat = ["Akkurat-Regular", "Akkurat-Bold"].allSatisfy { NSFont(name: $0, size: 12) != nil }

    /// For everything around the notes.
    static func sans(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        (akkurat ? NSFont(name: weight == .regular ? "Akkurat-Regular" : "Akkurat-Bold", size: size) : nil)
            ?? .monospacedDigitSystemFont(ofSize: size, weight: weight)
    }

    /// The note font family. Settings picks it and `defaults` key `font` keeps it.
    /// OpenMono ships in the bundle and stands in when the family is missing. Main thread only.
    nonisolated(unsafe) static var noteFamily = resolve(UserDefaults.standard.string(forKey: "font"))

    /// A family name, or a PostScript name before the weight as older versions stored it (iAWriterMonoV).
    static func resolve(_ name: String?) -> String {
        guard let name, !name.isEmpty else { return "OpenMono" }
        if !uprights(name).isEmpty { return name }
        return NSFont(name: name + "-Regular", size: 12)?.familyName ?? "OpenMono"
    }

    /// Font families in ~/Library/Fonts, sorted. macOS's own fonts stay out.
    static func installedFamilies() -> [String] {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Fonts")
        var families = Set<String>()
        for case let url as URL in FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) ?? FileManager.DirectoryEnumerator() {
            for d in CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] ?? [] {
                if let family = CTFontDescriptorCopyAttribute(d, kCTFontFamilyNameAttribute) as? String { families.insert(family) }
            }
        }
        return families.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// The note font. Faces are picked upright and at normal width, so condensed widths never get picked.
    /// A missing weight takes the nearest one.
    static func mono(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        let target = weight >= .bold ? 0.4 : weight >= .semibold ? 0.3 : 0
        let key = "\(noteFamily) \(target)"
        if faceCache[key] == nil { faceCache[key] = face(noteFamily, target) }
        return faceCache[key]!.flatMap { NSFont(name: $0, size: size) } ?? .monospacedSystemFont(ofSize: size, weight: weight)
    }

    nonisolated(unsafe) private static var faceCache: [String: String?] = [:]

    /// Regular, SemiBold and Bold by style name where the family has them, else by nearest weight.
    private static func face(_ family: String, _ target: Double) -> String? {
        let faces = uprights(family)
        let styles = target >= 0.4 ? ["Bold"] : target >= 0.3 ? ["SemiBold", "Semibold"] : ["Regular", "Book", "Roman"]
        if let named = styles.lazy.compactMap({ s in faces.first { $0.style == s } }).first { return named.name }
        return faces.min { abs($0.weight - target) < abs($1.weight - target) }?.name
    }

    private static func uprights(_ family: String) -> [(name: String, style: String, weight: Double)] {
        let query = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: family] as CFDictionary)
        let all = CTFontDescriptorCreateMatchingFontDescriptors(query, NSSet(object: kCTFontFamilyNameAttribute)) as? [CTFontDescriptor] ?? []
        return all.compactMap { d -> (name: String, style: String, weight: Double)? in
            let traits = CTFontDescriptorCopyAttribute(d, kCTFontTraitsAttribute) as? [CFString: Any] ?? [:]
            let symbolic = (traits[kCTFontSymbolicTrait] as? NSNumber)?.uint32Value ?? 0
            let width = (traits[kCTFontWidthTrait] as? NSNumber)?.doubleValue ?? 0
            guard symbolic & CTFontSymbolicTraits.traitItalic.rawValue == 0, abs(width) < 0.05,
                  let name = CTFontDescriptorCopyAttribute(d, kCTFontNameAttribute) as? String else { return nil }
            let style = CTFontDescriptorCopyAttribute(d, kCTFontStyleNameAttribute) as? String ?? ""
            return (name, style, (traits[kCTFontWeightTrait] as? NSNumber)?.doubleValue ?? 0)
        }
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

/// Akkurat sits high in its line box, so `drop` lowers it to center its capitals.
struct Sans {
    let font: Font, drop: CGFloat

    static func sans(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> Sans {
        Sans(font: Font(Theme.sans(size, weight)), drop: Theme.akkurat ? size * 0.2 : 0)
    }
}

extension Text {
    func font(_ s: Sans) -> Text { s.drop == 0 ? font(s.font) : font(s.font).baselineOffset(-s.drop) }

    func ink(_ size: CGFloat = 13) -> Text { font(.sans(size)).foregroundStyle(Color(Theme.ink)) }
    func soft(_ size: CGFloat = 13) -> Text { font(.sans(size)).foregroundStyle(Color(Theme.soft)) }
}

extension View {
    /// For fields, which ignore a baseline offset.
    func font(_ s: Sans) -> some View { font(s.font).offset(y: s.drop / 2) }
}
