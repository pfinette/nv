import AppKit
import SwiftUI

// The note editor. An NSTextView, so spell check, dictation, Services
// and emoji work. Markdown is styled in place and the marks stay visible, dimmed.
// The editor shows the text after the frontmatter. Tags are edited in the footer.
// ⌘-click opens a link. ⌘B, ⌘I and ⌘K wrap the selection as Post does.

extension NSAttributedString.Key {
    /// The URL a ⌘-click on this text opens. Set by the styler, never saved.
    static let linkURL = NSAttributedString.Key("linkURL")
}

final class TextView: NSTextView {
    var keyHandler: ((NSEvent) -> Bool)?
    /// Held here because NSTextStorage keeps its delegate weakly.
    var styler: MarkdownStyler?

    /// The widest the text column grows, 72 characters of 14 pt OpenMono after the gutter.
    static let measure: CGFloat = 640

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        textContainer?.containerSize = NSSize(width: max(0, min(size.width - 2 * textContainerInset.width, Self.measure)), height: .greatestFiniteMagnitude)
    }

    override func keyDown(with event: NSEvent) {
        if !hasMarkedText(), keyHandler?(event) == true { return }
        super.keyDown(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command), let url = url(at: event) {
            NSWorkspace.shared.open(url)
            return
        }
        super.mouseDown(with: event)
    }

    /// The link under the pointer, if the pointer sits on the glyph itself.
    private func url(at event: NSEvent) -> URL? {
        guard let lm = layoutManager, let tc = textContainer, let ts = textStorage, ts.length > 0 else { return nil }
        let p = convert(event.locationInWindow, from: nil)
        let pt = NSPoint(x: p.x - textContainerOrigin.x, y: p.y - textContainerOrigin.y)
        let glyph = lm.glyphIndex(for: pt, in: tc)
        guard lm.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: tc).contains(pt) else { return nil }
        return ts.attribute(.linkURL, at: lm.characterIndexForGlyph(at: glyph), effectiveRange: nil) as? URL
    }

    // MARK: Marks

    @objc func toggleBold(_ sender: Any?) { wrap("**", "**") }
    @objc func toggleItalic(_ sender: Any?) { wrap("*", "*") }
    @objc func insertMarkdownLink(_ sender: Any?) { wrap("[", "]()", caretInParens: true) }

    /// Wraps the selection in marks. The selection stays on the same text, or the caret lands
    /// between the marks. A link leaves the caret between its parentheses, ready for the URL.
    private func wrap(_ open: String, _ close: String, caretInParens: Bool = false) {
        let r = selectedRange()
        let inner = (string as NSString).substring(with: r)
        let o = (open as NSString).length
        guard shouldChangeText(in: r, replacementString: open + inner + close) else { return }
        replaceCharacters(in: r, with: open + inner + close)
        didChangeText()
        setSelectedRange(caretInParens
            ? NSRange(location: r.location + o + r.length + 2, length: 0)
            : NSRange(location: r.location + o, length: r.length))
    }
}

// MARK: Markdown styling

/// Restyles the edited lines after every edit, plus a line on each side.
/// Every mark lives on one line, so that covers everything an edit can change.
final class MarkdownStyler: NSObject, NSTextStorageDelegate {
    let baseFont: NSFont
    weak var textView: NSTextView?

    /// Body text starts this far in, so heading marks can hang to its left.
    static let gutter: CGFloat = 28

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    private static let heading = re("^(#{1,5}) ", .anchorsMatchLines)
    private static let table = re("^\\|.*$", .anchorsMatchLines)
    private static let list = re("^[ \\t]*([-*+] |\\d+\\. )", .anchorsMatchLines)
    private static let quote = re("^(> )", .anchorsMatchLines)
    private static let code = re("`([^`\\n]+)`")
    private static let bold = re("\\*\\*([^*\\n]+?)\\*\\*")
    private static let italic = re("(?<![*\\w])\\*([^*\\s][^*\\n]*?)\\*(?![*\\w])|(?<![_\\w])_([^_\\s][^_\\n]*?)_(?![_\\w])")
    private static let link = re("\\[([^\\]\\n]+)\\]\\(([^)\\s]+)\\)")

    /// Heading sizes for levels 1 to 5. Mono runs wide, so the scale stays gentle over the 14 pt body.
    private static let headingSizes: [CGFloat] = [21, 17.5, 15.5, 14, 14]
    private static let markSize: CGFloat = 12

    private static func re(_ pattern: String, _ options: NSRegularExpression.Options = []) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    init(baseFont: NSFont) {
        self.baseFont = baseFont
        super.init()
    }

    var base: [NSAttributedString.Key: Any] {
        [.font: baseFont, .foregroundColor: Theme.screenText, .paragraphStyle: paragraph()]
    }

    /// The body paragraph style, adjusted by `change`.
    private func paragraph(_ change: (NSMutableParagraphStyle) -> Void = { _ in }) -> NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = baseFont.pointSize * 0.5
        p.firstLineHeadIndent = Self.gutter
        p.headIndent = Self.gutter
        change(p)
        return p
    }

    /// The editor lives on the main thread, so its text storage edits arrive there too.
    func textStorage(_ storage: NSTextStorage, didProcessEditing mask: NSTextStorageEditActions, range: NSRange, changeInLength delta: Int) {
        guard mask.contains(.editedCharacters) else { return }
        let tv = textView
        guard MainActor.assumeIsolated({ tv?.hasMarkedText() }) != true else { return }
        style(storage, around: range)
    }

    /// Styles the lines around `edited`, or the whole text when `edited` is nil.
    func style(_ s: NSTextStorage, around edited: NSRange? = nil) {
        let text = s.string
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)

        // A heading shrinks the blank line after it, so a line's style depends on the line before.
        // Reset the edited lines and the line after them, and match from the line before them.
        var reset = full, area = full
        if let e = edited, NSMaxRange(e) <= ns.length {
            let lines = ns.lineRange(for: e)
            let lo = lines.location > 0 ? ns.lineRange(for: NSRange(location: lines.location - 1, length: 0)).location : 0
            let hi = NSMaxRange(lines) < ns.length ? NSMaxRange(ns.lineRange(for: NSRange(location: NSMaxRange(lines), length: 0))) : NSMaxRange(lines)
            reset = NSRange(location: lines.location, length: hi - lines.location)
            area = NSRange(location: lo, length: hi - lo)
        }
        s.setAttributes(base, range: reset)

        let dim: (NSRange) -> Void = { s.addAttribute(.foregroundColor, value: Theme.screenDim, range: $0) }
        let claimed = NSMutableIndexSet()
        let free: (NSRange) -> Bool = { !claimed.intersects(in: $0) }

        // Tables already line up in mono. Nothing styles inside them.
        for m in Self.table.matches(in: text, range: area) where free(m.range) {
            claimed.add(in: m.range)
        }

        // Block marks.
        // Headings get room above and sit close to the text they introduce. Their marks hang
        // small in the gutter, so heading text lines up with the body. Deep levels shrink to fit.
        for m in Self.heading.matches(in: text, range: area) where free(m.range) {
            let size = Self.headingSizes[m.range(at: 1).length - 1]
            let line = ns.lineRange(for: m.range)
            let marks = ns.substring(with: m.range) as NSString
            let fit = Self.gutter / marks.size(withAttributes: [.font: Theme.mono(Self.markSize, .semibold)]).width
            let markFont = Theme.mono(Self.markSize * min(1, fit), .semibold)
            let mark = marks.size(withAttributes: [.font: markFont]).width
            s.addAttributes([.font: Theme.mono(size, .bold), .paragraphStyle: paragraph {
                $0.firstLineHeadIndent = max(0, Self.gutter - mark)
                $0.lineSpacing = size * 0.2
                $0.paragraphSpacingBefore = size * 0.55
            }], range: line)
            s.addAttributes([.font: markFont, .foregroundColor: Theme.screenFaint], range: m.range)
            // A blank line after a heading shrinks, so the heading binds to what follows.
            let next = NSMaxRange(line)
            if next < NSMaxRange(area), ns.character(at: next) == 10 {
                s.addAttribute(.paragraphStyle, value: paragraph { $0.maximumLineHeight = 8; $0.lineSpacing = 0 }, range: NSRange(location: next, length: 1))
            }
        }
        for m in Self.list.matches(in: text, range: area) where free(m.range) {
            let marker = (ns.substring(with: m.range) as NSString).size(withAttributes: [.font: baseFont]).width
            s.addAttribute(.paragraphStyle, value: paragraph { $0.headIndent += marker }, range: ns.lineRange(for: m.range))
            dim(m.range(at: 1))
        }
        for m in Self.quote.matches(in: text, range: area) where free(m.range) {
            dim(ns.lineRange(for: m.range))
        }

        // Inline marks. Code claims its range first so nothing styles inside it.
        for m in Self.code.matches(in: text, range: area) where free(m.range) {
            s.addAttributes([.backgroundColor: Theme.unlit], range: m.range)
            dim(NSRange(location: m.range.location, length: 1))
            dim(NSRange(location: NSMaxRange(m.range) - 1, length: 1))
            claimed.add(in: m.range)
        }
        for m in Self.link.matches(in: text, range: area) where free(m.range) {
            let label = m.range(at: 1)
            dim(m.range)
            s.addAttribute(.foregroundColor, value: Theme.screenText, range: label)
            if let url = URL(string: ns.substring(with: m.range(at: 2))) {
                s.addAttributes([.underlineStyle: NSUnderlineStyle.single.rawValue, .underlineColor: Theme.screenDim, .linkURL: url], range: label)
            }
            claimed.add(in: m.range)
        }
        for (regex, trait) in [(Self.bold, NSFontTraitMask.boldFontMask), (Self.italic, .italicFontMask)] {
            for m in regex.matches(in: text, range: area) where free(m.range) {
                let inner = m.range(at: 1).location != NSNotFound ? m.range(at: 1) : m.range(at: 2)
                s.enumerateAttribute(.font, in: inner) { value, r, _ in
                    guard let f = value as? NSFont else { return }
                    s.addAttribute(.font, value: NSFontManager.shared.convert(f, toHaveTrait: trait), range: r)
                }
                dim(NSRange(location: m.range.location, length: inner.location - m.range.location))
                dim(NSRange(location: NSMaxRange(inner), length: NSMaxRange(m.range) - NSMaxRange(inner)))
            }
        }

        // Bare URLs and emails get a dotted underline.
        for m in Self.detector?.matches(in: text, range: area) ?? [] where free(m.range) {
            guard let url = m.url else { continue }
            s.addAttributes([.underlineStyle: NSUnderlineStyle.single.union(.patternDot).rawValue, .underlineColor: Theme.screenDim, .linkURL: url], range: m.range)
        }

        // Resetting attributes drops the fallback fonts AppKit chose, so emoji vanish until it picks them again.
        s.fixAttributes(in: area)
        let tv = textView
        MainActor.assumeIsolated { tv?.needsDisplay = true }
    }
}

// MARK: SwiftUI wrapper

/// Shows the selected note and writes edits back to the store.
struct NoteEditor: NSViewRepresentable {
    let note: Note
    let focus: (tick: Int, atEnd: Bool)

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let font = Theme.mono(14)
        let tv = TextView(usingTextLayoutManager: false)
        tv.isRichText = false
        tv.allowsUndo = true
        tv.drawsBackground = false
        tv.textContainerInset = NSSize(width: 16, height: 26)
        tv.textContainer?.widthTracksTextView = false
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticLinkDetectionEnabled = false
        tv.isContinuousSpellCheckingEnabled = true
        tv.insertionPointColor = Theme.screenText
        tv.font = font
        let styler = MarkdownStyler(baseFont: font)
        styler.textView = tv
        tv.styler = styler
        tv.textStorage?.delegate = styler
        tv.typingAttributes = styler.base
        tv.delegate = context.coordinator
        // Esc goes back to the search field.
        tv.keyHandler = { e in
            guard e.keyCode == 53 else { return false }
            Store.shared.focusSearch += 1
            return true
        }

        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = tv
        context.coordinator.tv = tv
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let c = context.coordinator
        guard let tv = c.tv else { return }
        if c.url != note.url {
            c.url = note.url
            tv.string = note.bodyText
            tv.undoManager?.removeAllActions()
            tv.setSelectedRange(NSRange(location: 0, length: 0))
            tv.scrollToBeginningOfDocument(nil)
        } else if tv.string != note.bodyText {
            // Changed on disk. Keep the caret where it was, as far as the text allows.
            let sel = tv.selectedRange()
            tv.string = note.bodyText
            tv.setSelectedRange(NSRange(location: min(sel.location, (note.bodyText as NSString).length), length: 0))
        }
        if c.focusTick != focus.tick {
            c.focusTick = focus.tick
            let end = (tv.string as NSString).length
            DispatchQueue.main.async {
                tv.window?.makeFirstResponder(tv)
                if focus.atEnd { tv.setSelectedRange(NSRange(location: end, length: 0)) }
                tv.scrollRangeToVisible(tv.selectedRange())
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        weak var tv: TextView?
        var url: URL?
        var focusTick = 0

        func textDidChange(_ n: Notification) {
            guard let tv, let url else { return }
            let text = tv.string
            MainActor.assumeIsolated { Store.shared.update(url, body: text) }
        }
    }
}
