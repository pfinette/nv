import AppKit
import SwiftUI
import TextKit

// The note editor. An NSTextView, so spell check, dictation, Services
// and emoji work. Markdown is styled in place and the marks stay visible, dimmed.
// The editor shows the text after the frontmatter. Tags are edited in the footer.
// ⌘-click opens a link. ⌘B, ⌘I and ⌘K wrap the selection as Post does.

final class TextView: MarkdownTextView {
    /// Held here because NSTextStorage keeps its delegate weakly.
    var styler: MarkdownStyler?

    static var font: NSFont { Theme.mono(16) }
    static let inset = NSSize(width: 24, height: 14)
    /// AppKit's own margin on each side of a line.
    private static let padding: CGFloat = 5
    /// Where the text starts, so the tags below line up with it.
    static let leading = inset.width + padding + MarkdownStyler.gutter
    /// The widest the text column grows, 64 characters after the gutter.
    static var measure: CGFloat { ceil(2 * padding + MarkdownStyler.gutter + 64 * ("0" as NSString).size(withAttributes: [.font: font]).width) }

    /// AppKit moves the text sideways when the column is wider than the view allows. Keep it over its tags.
    override var textContainerOrigin: NSPoint { NSPoint(x: Self.inset.width, y: Self.inset.height) }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        textContainer?.containerSize = NSSize(width: max(0, min(size.width - textContainerInset.width - 8, Self.measure)), height: .greatestFiniteMagnitude)
    }

    /// Mono runs wide, so the heading sizes stay close to the 16 pt body.
    static var look: MarkdownStyler.Look {
        .init(body: font, font: { Theme.mono($0, $1) }, headings: [24, 20, 17.5, 16, 16], mark: 13, ink: Theme.ink, soft: Theme.soft, quiet: Theme.quiet)
    }
}

// MARK: SwiftUI wrapper

/// Shows the selected note and writes edits back to the store.
struct NoteEditor: NSViewRepresentable {
    let note: Note
    let focus: (tick: Int, atEnd: Bool)

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let tv = TextView(usingTextLayoutManager: false)
        tv.setUp(font: TextView.font, scrolls: true)
        tv.textContainerInset = TextView.inset
        let styler = MarkdownStyler(TextView.look)
        styler.textView = tv
        tv.styler = styler
        tv.textStorage?.delegate = styler
        tv.layoutManager?.delegate = styler
        tv.presentsLinks = true
        tv.enableCleanMarkdown()
        tv.typingAttributes = styler.base
        tv.delegate = context.coordinator
        // Esc goes back to the search field.
        tv.keyHandler = { e in
            guard e.keyCode == 53 else { return false }
            Store.shared.focusSearch += 1
            return true
        }

        context.coordinator.tv = tv
        return NSScrollView(around: tv)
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
