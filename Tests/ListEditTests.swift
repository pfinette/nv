import XCTest
@testable import nv

final class ListEditTests: XCTestCase {
    /// Applies Return at the `|` and returns the text with `|` at the new caret, or nil for a plain newline.
    private func enter(_ s: String) -> String? {
        let caret = (s as NSString).range(of: "|").location
        let text = (s as NSString).replacingCharacters(in: NSRange(location: caret, length: 1), with: "")
        return ListEdit.newline(in: text, at: caret).map(result(text))
    }

    private func tab(_ s: String, outdent: Bool = false) -> String? {
        let caret = (s as NSString).range(of: "|").location
        let text = (s as NSString).replacingCharacters(in: NSRange(location: caret, length: 1), with: "")
        return ListEdit.indent(in: text, at: caret, outdent: outdent).map(result(text))
    }

    private func result(_ text: String) -> (ListEdit.Edit) -> String {
        { e in
            let out = (text as NSString).replacingCharacters(in: e.range, with: e.text) as NSString
            return out.replacingCharacters(in: NSRange(location: e.caret, length: 0), with: "|")
        }
    }

    func testContinuesBullets() {
        XCTAssertEqual(enter("- milk|"), "- milk\n- |")
        XCTAssertEqual(enter("* **Bold:** text|"), "* **Bold:** text\n* |")
        XCTAssertEqual(enter("+ one|\n+ two"), "+ one\n+ |\n+ two")
        XCTAssertEqual(enter("intro\n  - nested|"), "intro\n  - nested\n  - |")
    }

    func testContinuesNumbers() {
        XCTAssertEqual(enter("1. first|"), "1. first\n2. |")
        XCTAssertEqual(enter("  9) ninth|"), "  9) ninth\n  10) |")
    }

    func testContinuesTasksUnchecked() {
        XCTAssertEqual(enter("- [x] done|"), "- [x] done\n- [ ] |")
    }

    func testContinuesQuotes() {
        XCTAssertEqual(enter("> said|"), "> said\n> |")
        XCTAssertEqual(enter("> > deep|"), "> > deep\n> > |")
    }

    func testSplitsAtCaret() {
        XCTAssertEqual(enter("- milk| and eggs"), "- milk\n- | and eggs")
    }

    func testClearsEmptyItem() {
        XCTAssertEqual(enter("- milk\n- |"), "- milk\n|")
        XCTAssertEqual(enter("- milk\n  - |\nafter"), "- milk\n|\nafter")
        XCTAssertEqual(enter("1. |"), "|")
        XCTAssertEqual(enter("> |"), "|")
    }

    func testLeavesOtherLinesToAppKit() {
        XCTAssertNil(enter("plain|"))
        XCTAssertNil(enter("|- at the start"))
        XCTAssertNil(enter("-|"))
        XCTAssertNil(enter("**bold**|"))
        XCTAssertNil(enter("---|"))
        XCTAssertNil(enter("2026 | June|"))
        XCTAssertNil(enter("|"))
    }

    func testOnlyTheCaretLineCounts() {
        XCTAssertNil(enter("- item\nplain|"))
        XCTAssertEqual(enter("plain\n- item|\nplain"), "plain\n- item\n- |\nplain")
    }

    func testIndentsItems() {
        XCTAssertEqual(tab("- mi|lk"), "  - mi|lk")
        XCTAssertEqual(tab("a\n1. one|"), "a\n  1. one|")
        XCTAssertNil(tab("plain|"))
    }

    func testOutdentsItems() {
        XCTAssertEqual(tab("  - mi|lk", outdent: true), "- mi|lk")
        XCTAssertEqual(tab("\t- milk|", outdent: true), "- milk|")
        XCTAssertEqual(tab(" |- milk", outdent: true), "|- milk")
        XCTAssertNil(tab("- milk|", outdent: true))
    }

    func testCountsUTF16() {
        XCTAssertEqual(enter("- 🧗 climb|"), "- 🧗 climb\n- |")
        XCTAssertEqual(tab("- 🧗|", outdent: false), "  - 🧗|")
    }
}

/// Drives the real text view through AppKit's command path, the one a keypress takes.
@MainActor final class TextViewListTests: XCTestCase {
    func testKeysEditListsAndUndo() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: .titled, backing: .buffered, defer: true)
        let tv = TextView(frame: window.contentLayoutRect)
        tv.allowsUndo = true
        window.contentView = tv
        tv.string = "- tent"
        tv.setSelectedRange(NSRange(location: 6, length: 0))

        tv.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        XCTAssertEqual(tv.string, "- tent\n- ")
        tv.doCommand(by: #selector(NSResponder.insertTab(_:)))
        XCTAssertEqual(tv.string, "- tent\n  - ")
        tv.doCommand(by: #selector(NSResponder.insertBacktab(_:)))
        XCTAssertEqual(tv.string, "- tent\n- ")
        tv.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        XCTAssertEqual(tv.string, "- tent\n")
        XCTAssertEqual(tv.selectedRange(), NSRange(location: 7, length: 0))

        // Without an event loop the four edits share one undo group. In the app each key gets its own.
        tv.undoManager?.undo()
        XCTAssertEqual(tv.string, "- tent")

        tv.string = "plain"
        tv.setSelectedRange(NSRange(location: 5, length: 0))
        tv.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        XCTAssertEqual(tv.string, "plain\n")
    }
}
