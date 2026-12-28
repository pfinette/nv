import XCTest
@testable import nv

// Made-up titles, shaped like a real notes folder.

final class MatcherTests: XCTestCase {
    private let titles = [
        "Solo Climbs", "Climbing", "Climbing Gear & Kit", "Foot Profile & Climbing Shoe Fit",
        "Alpine Summer Kit (Zürich)", "Car Sound System Tuning",
        "Camper Van Sound System Tuning", "Audio Recording", "Grandma’s Recipes",
        "Travel Checklist", "Travel Destinations", "Shell Commands", "Git Reference", "Buy",
        "Monthly Budget Review - Bank to Spreadsheet", "Conway's Law — Reading Notes",
    ]

    private var notes: [Note] {
        titles.enumerated().map { i, t in
            let body = t == "Alpine Summer Kit (Zürich)" ? "| Multipitch climbing | Base |" : "plain text"
            return Note(url: URL(fileURLWithPath: "/notes/\(t).md"), text: body, modified: Date(timeIntervalSince1970: Double(i)))
        }
    }

    private func top(_ q: String, _ n: Int = 1) -> [String] {
        Array(Matcher.search(q, in: notes).prefix(n).map(\.note.title))
    }

    /// The store searches the last results while the query grows. That must find what a full search finds.
    func testNarrowingFindsWhatAFullSearchFinds() {
        for q in ["clm gear", "kit alp", "#cl sound", "grandma's", "sys t"] {
            var hits = Matcher.search("", in: notes)
            for end in q.indices.dropFirst() + [q.endIndex] {
                let p = String(q[..<end])
                hits = Matcher.search(p, in: hits.map(\.note))
                XCTAssertEqual(hits.map(\.id), Matcher.search(p, in: notes).map(\.id), p)
            }
        }
    }

    func testExactWordBeatsLongerTitles() {
        XCTAssertEqual(top("climbing"), ["Climbing"])
    }

    func testFuzzyAcrossWordStarts() {
        XCTAssertEqual(top("clm gear"), ["Climbing Gear & Kit"])
        XCTAssertEqual(top("car sound"), ["Car Sound System Tuning"])
        XCTAssertEqual(top("budget bank"), ["Monthly Budget Review - Bank to Spreadsheet"])
    }

    func testWordOrderDoesNotMatter() {
        XCTAssertEqual(top("kit alp"), ["Alpine Summer Kit (Zürich)"])
    }

    func testFoldsCaseQuotesAndAccents() {
        XCTAssertEqual(top("grandma's"), ["Grandma’s Recipes"])
        XCTAssertEqual(top("GRANDMAS"), ["Grandma’s Recipes"])
        XCTAssertEqual(Matcher.fold("Zürich"), Matcher.fold("zurich"))
    }

    func testBodyMatchesNeedAWordStartAndRankAfterTitles() {
        let hits = Matcher.search("multipitch", in: notes)
        XCTAssertEqual(hits.map(\.note.title), ["Alpine Summer Kit (Zürich)"])
        XCTAssertFalse(hits[0].inTitle)
        XCTAssertEqual(hits[0].snippet?.text, "| Multipitch climbing | Base |")
        XCTAssertEqual(hits[0].snippet?.hits, Array(2..<12))
        // "ultipitch" is inside a word, so it doesn't match.
        XCTAssertTrue(Matcher.search("ultipitch", in: notes).isEmpty)
        let climb = Matcher.search("climb", in: notes)
        XCTAssertEqual(climb.last?.note.title, "Alpine Summer Kit (Zürich)")
        XCTAssertEqual(climb.filter(\.inTitle).count, 4)
    }

    func testTitleHitsMarkTheMatchedLetters() {
        let hit = Matcher.search("climb", in: notes).first { $0.note.title == "Solo Climbs" }
        XCTAssertEqual(hit?.titleHits, [5, 6, 7, 8, 9])
    }

    func testEmptyQueryListsNewestFirst() {
        XCTAssertEqual(top("", 2), ["Conway's Law — Reading Notes", "Monthly Budget Review - Bank to Spreadsheet"])
    }

    func testTagWordsFilter() {
        let tagged = Note(url: URL(fileURLWithPath: "/notes/Kelso.md"), text: "---\ntags: [climbing, colorado]\n---\nRidge", modified: .now)
        XCTAssertEqual(Matcher.search("#clim", in: notes + [tagged]).map(\.note.title), ["Kelso"])
        XCTAssertEqual(Matcher.search("#colorado ridge", in: notes + [tagged]).map(\.note.title), ["Kelso"])
        XCTAssertTrue(Matcher.search("#travel", in: notes + [tagged]).isEmpty)
        XCTAssertEqual(Matcher.search("#untagged", in: notes + [tagged]).count, notes.count)
        XCTAssertEqual(top("#untagged clm gear"), ["Climbing Gear & Kit"])
    }
}

final class FrontmatterTests: XCTestCase {
    func testReadsInlineAndListTags() {
        XCTAssertEqual(Frontmatter.tags("---\ntags: [Climbing, \"road trip\", #colorado]\n---\nx"), ["climbing", "road-trip", "colorado"])
        XCTAssertEqual(Frontmatter.tags("---\ntitle: x\ntags:\n  - a\n  - b\n---\n"), ["a", "b"])
        XCTAssertEqual(Frontmatter.tags("# No frontmatter\n---\ntags: [a]\n---"), [])
    }

    func testSettingTagsKeepsEverythingElse() {
        XCTAssertEqual(Frontmatter.setting(["a", "b"], in: "# Title\n\nBody"), "---\ntags: [a, b]\n---\n# Title\n\nBody")
        XCTAssertEqual(Frontmatter.setting(["c"], in: "---\ntitle: x\ntags:\n  - a\n  - b\nother: y\n---\nBody"),
                       "---\ntitle: x\ntags: [c]\nother: y\n---\nBody")
        XCTAssertEqual(Frontmatter.setting(["c"], in: "---\ntitle: x\n---\nBody"), "---\ntags: [c]\ntitle: x\n---\nBody")
    }

    func testBodyExcludesFrontmatter() {
        let n = Note(url: URL(fileURLWithPath: "/notes/A.md"), text: "---\ntags: [x]\n---\nHello", modified: .now)
        XCTAssertEqual(String(n.body), "Hello")
        XCTAssertEqual(n.tags, ["x"])
    }

    /// Dashes typed at the top of the editor stay text, and tags only touch the frontmatter.
    func testEditsKeepFrontmatterAndBodyApart() {
        let typed = Note(url: URL(fileURLWithPath: "/notes/A.md"), text: "# A\n", modified: .now).with(body: "---\nx\n---\nhi")
        XCTAssertEqual(typed.head, "")
        XCTAssertEqual(typed.bodyText, "---\nx\n---\nhi")
        let tagged = typed.with(head: Frontmatter.setting(["a"], in: typed.head))
        XCTAssertEqual(tagged.text, "---\ntags: [a]\n---\n---\nx\n---\nhi")
        XCTAssertEqual(tagged.tags, ["a"])
        XCTAssertEqual(tagged.bodyText, typed.bodyText)
    }
}

final class RenameTests: XCTestCase {
    /// The only test that touches `Store.shared`, so it can point the store at a scratch folder.
    @MainActor func testRenameMovesTheFileAndItsHeading() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        UserDefaults.standard.set(dir.path, forKey: "folder")
        defer { UserDefaults.standard.removeObject(forKey: "folder") }
        try "---\ntags: [a]\n---\n# Old\n\nBody".write(to: dir.appendingPathComponent("Old.md"), atomically: true, encoding: .utf8)
        try "x".write(to: dir.appendingPathComponent("Taken.md"), atomically: true, encoding: .utf8)
        let store = Store.shared
        XCTAssertEqual(store.root, dir.standardizedFileURL)
        store.scan()
        let old = try XCTUnwrap(store.notes.first { $0.title == "Old" }).url

        store.rename(old, to: "taken")
        XCTAssertTrue(FileManager.default.fileExists(atPath: old.path), "a taken title leaves the file alone")

        store.rename(old, to: "New: one")
        let new = dir.appendingPathComponent("New- one.md")
        XCTAssertEqual(try String(contentsOf: new, encoding: .utf8), "---\ntags: [a]\n---\n# New- one\n\nBody")
        XCTAssertEqual(store.selected, new.standardizedFileURL)
        XCTAssertEqual(store.notes.map(\.title).sorted(), ["New- one", "Taken"])

        store.rename(new.standardizedFileURL, to: "NEW- ONE")
        XCTAssertEqual(store.notes.map(\.title).sorted(), ["NEW- ONE", "Taken"], "a change of case renames too")
    }
}

final class StylerTests: XCTestCase {
    /// Restyling only the edited lines must leave the text styled as a full restyle would.
    @MainActor func testEditedLinesMatchAFullRestyle() {
        let start = "---\ntags: [a]\n---\n# Title\n\nBody with `code` and **bold**.\n\n## Next\n- item\n"
        let edits: [(NSRange, String)] = [
            (NSRange(location: 4, length: 0), "x"),     // inside the frontmatter
            (NSRange(location: 15, length: 3), ""),     // the closing dashes
            (NSRange(location: 21, length: 0), "#"),    // a heading level
            (NSRange(location: 45, length: 0), "\n# New\n"),
            (NSRange(location: 26, length: 0), "\n"),   // Return after the title
            (NSRange(location: 0, length: 4), ""),      // the opening dashes
        ]
        let live = NSTextStorage(string: start)
        let styler = MarkdownStyler(baseFont: Theme.sans(15))
        live.delegate = styler
        live.replaceCharacters(in: NSRange(location: 0, length: live.length), with: start)
        for (r, s) in edits {
            live.replaceCharacters(in: r, with: s)
            let fresh = NSTextStorage(string: live.string)
            let check = MarkdownStyler(baseFont: Theme.sans(15))
            fresh.delegate = check
            fresh.replaceCharacters(in: NSRange(location: 0, length: fresh.length), with: live.string)
            XCTAssertTrue(live.isEqual(to: fresh), "after replacing \(r) with \(s.debugDescription)")
        }
    }

    @MainActor func testGapAfterAHeadingOpensUnderTheCaret() {
        let tv = TextView(usingTextLayoutManager: false)
        tv.frame = NSRect(x: 0, y: 0, width: 700, height: 500)
        let styler = MarkdownStyler(baseFont: TextView.font)
        styler.textView = tv
        tv.styler = styler
        tv.textStorage?.delegate = styler
        tv.typingAttributes = styler.base
        tv.string = "# Title\n\nText.\n"

        let lm = tv.layoutManager!, body = "Text."
        func top() -> CGFloat {
            lm.lineFragmentRect(forGlyphAt: lm.glyphIndexForCharacter(at: (tv.string as NSString).range(of: body).location), effectiveRange: nil).minY
        }
        let end = (tv.string as NSString).length
        tv.setSelectedRange(NSRange(location: end, length: 0))
        let tight = top()
        tv.setSelectedRange(NSRange(location: 8, length: 0))
        let open = top()
        XCTAssertGreaterThan(open, tight + 5, "the caret opens the gap")
        tv.insertText("x", replacementRange: tv.selectedRange())
        XCTAssertEqual(top(), open, accuracy: 0.5, "typing moves nothing")
        tv.deleteBackward(nil)
        XCTAssertEqual(top(), open, accuracy: 0.5, "nor does deleting it")
        tv.setSelectedRange(NSRange(location: 0, length: 0))
        XCTAssertEqual(top(), tight, accuracy: 0.5, "the gap closes behind the caret")

        // Return at the end of the heading lands on an open line.
        tv.setSelectedRange(NSRange(location: 7, length: 0))
        tv.insertNewline(nil)
        let fresh = top()
        tv.insertText("x", replacementRange: tv.selectedRange())
        XCTAssertEqual(top(), fresh, accuracy: 0.5)

        // An edit above the open gap doesn't lose track of it.
        tv.string = "# Title\n\nText.\n"
        tv.setSelectedRange(NSRange(location: 8, length: 0))
        tv.insertText("Up\n\n", replacementRange: NSRange(location: 0, length: 0))
        tv.setSelectedRange(NSRange(location: 0, length: 0))
        let kept = top()
        tv.string = "Up\n\n# Title\n\nText.\n"
        tv.setSelectedRange(NSRange(location: 0, length: 0))
        XCTAssertEqual(top(), kept, accuracy: 0.5)
    }

    /// Heading text starts where body text does, at every level.
    @MainActor func testHeadingTextLinesUpWithBody() {
        let text = "Body\n# One\n## Two\n### Three\n#### Four\n##### Five\n"
        let storage = NSTextStorage(string: text)
        let styler = MarkdownStyler(baseFont: Theme.sans(15))
        storage.delegate = styler
        storage.replaceCharacters(in: NSRange(location: 0, length: storage.length), with: text)
        let lm = NSLayoutManager()
        lm.addTextContainer(NSTextContainer(size: NSSize(width: 600, height: 10_000)))
        storage.addLayoutManager(lm)
        let x = { (i: Int) -> CGFloat in
            let g = lm.glyphIndexForCharacter(at: i)
            return lm.lineFragmentRect(forGlyphAt: g, effectiveRange: nil).minX + lm.location(forGlyphAt: g).x
        }
        let ns = text as NSString
        for word in ["One", "Two", "Three", "Four", "Five"] {
            XCTAssertEqual(x(ns.range(of: word).location), x(0), accuracy: 0.5, word)
        }
    }
}

final class RowDateTests: XCTestCase {
    @MainActor func testDatesReadAsWords() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "en_GB")
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Denver"))
        let at = { (y: Int, m: Int, d: Int, h: Int) in cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))! }
        let now = at(2026, 12, 12, 8)
        let when = { ResultRow.when($0, now: now, calendar: cal) }
        XCTAssertEqual(when(at(2026, 12, 12, 7)), "07:00")
        XCTAssertEqual(when(at(2026, 12, 11, 23)), "Yesterday", "nine hours ago, but not today")
        XCTAssertEqual(when(at(2026, 12, 6, 12)), "Sun")
        XCTAssertEqual(when(at(2026, 12, 5, 12)), "5 Dec", "a week back, the weekday would repeat")
        XCTAssertEqual(when(at(2025, 12, 20, 12)), "Dec 2025")
    }
}
