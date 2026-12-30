import AppKit
import SwiftUI
import TextKit

// An optional tag panel, then the search field with the results and the note under it.
// The note has its tags and the status below it.

struct RootView: View {
    let store = Store.shared

    var body: some View {
        HStack(spacing: 0) {
            if store.showTags { SidePanel().frame(width: 184) }
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    SearchField(text: Bindable(store).query, focusTick: store.focusSearch).offset(y: Theme.akkurat ? 2.6 : 0)
                    if !store.query.isEmpty { Text("\(store.hits.count) of \(store.notes.count)").soft() }
                }
                .padding(EdgeInsets(top: 38, leading: 24, bottom: 0, trailing: 36))
                .frame(height: 84, alignment: .top)
                HStack(spacing: 0) {
                    // The list runs to the bottom of the window.
                    ResultList().frame(width: 292)
                    VStack(spacing: 0) {
                        if let note = store.current {
                            NoteEditor(note: note, focus: store.focusEditor).id(store.noteFont)
                        } else {
                            empty
                        }
                        Footer()
                    }
                }
            }
            .background(Color(Theme.body))
        }
        .ignoresSafeArea()
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(newTitle.isEmpty ? "No notes" : "↩ creates “\(newTitle)”").ink(15).lineLimit(2)
            if !newTitle.isEmpty { Text("No note matches.").soft() }
        }
        .padding(.leading, TextView.leading).padding(.trailing, 36).padding(.top, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var newTitle: String {
        store.query.split(separator: " ").filter { !$0.hasPrefix("#") }.joined(separator: " ")
    }
}

// MARK: Side panel

/// Untagged is the one pile to empty. It has a dot in the margin while it holds something, and shows only then or while open.
/// It comes last, so no other row moves, and stays in view when the tags have to scroll.
struct SidePanel: View {
    let store = Store.shared

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 0) {
                tags
                untagged
            }
            VStack(spacing: 0) {
                ScrollView { tags }.scrollIndicators(.never)
                untagged
            }
        }
        .padding(.bottom, 24)
        // Puts the first row on the search field's baseline.
        .padding(.top, 47)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color(Theme.side))
    }

    private var tags: some View {
        VStack(alignment: .leading, spacing: 0) {
            row("All notes", on: activeTags.isEmpty) { setTag(nil) }
            Color.clear.frame(height: 20)
            ForEach(store.tags, id: \.self) { tag in
                row(tag, on: activeTags.contains(tag)) { setTag(tag) }
            }
        }
    }

    @ViewBuilder private var untagged: some View {
        let open = activeTags == [Matcher.untagged]
        if store.hasUntagged || open {
            row("Untagged", on: open, needsSorting: store.hasUntagged) { store.showUntagged() }.help("⌘U")
        }
    }

    private var activeTags: [String] {
        store.query.split(separator: " ").filter { $0.hasPrefix("#") }.map { Frontmatter.normalize(String($0)) }
    }

    private func setTag(_ tag: String?) {
        store.query = tag.map { "#\($0) " } ?? ""
        store.focusSearch += 1
    }

    private func row(_ title: String, on: Bool, needsSorting: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.sans(15, on ? .bold : .regular))
                .foregroundStyle(Color(on ? Theme.ink : Theme.soft)).lineLimit(1)
                .padding(.leading, 24).padding(.trailing, 8)
                .frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28, alignment: .leading)
                .overlay(alignment: .leading) {
                    if needsSorting {
                        // Akkurat's capitals center half a point above the row's middle.
                        Circle().fill(Color(Theme.ink)).frame(width: 6, height: 6).padding(.leading, 11).offset(y: Theme.akkurat ? -0.5 : 0)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(RowStyle())
        .focusEffectDisabled()
        .accessibilityValue(needsSorting ? "Needs sorting" : "")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Draws a hairline when Tab reaches the row, in place of the system's blue ring.
    private struct RowStyle: ButtonStyle {
        @Environment(\.isFocused) private var focused

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(focused ? Color(Theme.soft) : .clear, lineWidth: 1).padding(.horizontal, 6))
                .opacity(configuration.isPressed ? 0.6 : 1)
        }
    }
}

// MARK: Results

struct ResultList: View {
    let store = Store.shared

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    let firstText = store.hits.firstIndex { !$0.inTitle }
                    ForEach(Array(store.hits.enumerated()), id: \.element.id) { i, hit in
                        if i == firstText {
                            Text("In the text").soft(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 6)
                        }
                        ResultRow(hit: hit, selected: hit.id == store.selected)
                            .id(hit.id)
                            // One gesture, so a single click selects at once instead of waiting out a double click.
                            .onTapGesture {
                                if NSApp.currentEvent?.clickCount == 2 { store.open(hit.id) } else { store.selected = hit.id }
                            }
                    }
                }
                .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 12)
            }
            .scrollIndicators(.never)
            .onChange(of: store.selected) { _, url in
                if let url { proxy.scrollTo(url) }
            }
        }
    }
}

struct ResultRow: View {
    let hit: Hit
    let selected: Bool

    var body: some View {
        // The row moves as one, since the highlight wouldn't follow a baseline offset on the letters.
        let title = Sans.sans(15), small = Sans.sans(12)
        VStack(alignment: .leading, spacing: Theme.akkurat ? 4 : 1) {
            HStack(alignment: .firstTextBaseline) {
                Text(marked(hit.note.title, hit.titleHits)).font(title.font).lineLimit(1)
                Spacer(minLength: 8)
                Text(Self.when(hit.note.modified)).font(small.font).foregroundStyle(Color(Theme.soft)).fixedSize()
            }
            if let s = hit.snippet {
                Text(marked(s.text, s.hits)).font(small.font).foregroundStyle(Color(Theme.soft)).lineLimit(1)
            } else if !hit.note.tags.isEmpty {
                Text(hit.note.tags.joined(separator: ", ")).font(small.font).foregroundStyle(Color(Theme.soft)).lineLimit(1)
            }
        }
        .foregroundStyle(Color(Theme.ink))
        .offset(y: small.drop / 2)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(selected ? Color(Theme.sel) : .clear))
        .contentShape(Rectangle())
    }

    /// `s` with the letters at `hits` in ink on highlighter yellow.
    private func marked(_ s: String, _ hits: [Int]) -> AttributedString {
        var a = AttributedString(s)
        let chars = a.characters
        for h in hits where h < chars.count {
            let i = chars.index(chars.startIndex, offsetBy: h), r = i..<chars.index(after: i)
            a[r].backgroundColor = Color(Theme.highlight)
            a[r].foregroundColor = Color(Theme.ink)
        }
        return a
    }

    /// The time today, then Yesterday, the weekday for a week, the date this year, and the month before that.
    static func when(_ d: Date, now: Date = Date(), calendar cal: Calendar = .current) -> String {
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now)).day ?? 0
        let f = Date.FormatStyle(locale: cal.locale ?? .current, calendar: cal, timeZone: cal.timeZone)
        switch days {
        case ...0: return d.formatted(f.hour().minute())
        case 1: return "Yesterday"
        case ..<7: return d.formatted(f.weekday(.abbreviated))
        default:
            return cal.component(.year, from: d) == cal.component(.year, from: now)
                ? d.formatted(f.month(.abbreviated).day()) : d.formatted(f.month(.abbreviated).year())
        }
    }
}

// MARK: Footer

struct Footer: View {
    let store = Store.shared

    var body: some View {
        HStack(spacing: 18) {
            if let note = store.current {
                TagField(note: note).id(note.url).frame(minWidth: 100)
            } else {
                Spacer()
            }
            if let status = store.status { Text(status).ink().lineLimit(1).help(status).layoutPriority(0.5) }
            // A narrow window has no room for the buttons.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    KeyButton(title: "New", help: "Create a note with the words in the search field (⌘↩)") { store.newNote() }
                    KeyButton(title: "Tags", help: "Show or hide the tags (⌥⌘S)") { store.showTags.toggle() }
                }
                Color.clear.frame(width: 0, height: 28)
            }
            .layoutPriority(1)
        }
        .padding(EdgeInsets(top: 16, leading: TextView.leading, bottom: 24, trailing: 36))
    }
}

private struct KeyButton: View {
    let title: String, help: String
    let action: () -> Void

    var body: some View {
        // Each button has a shortcut, so Tab skips it.
        Button(action: action) { Text(title).ink() }.buttonStyle(Style()).focusable(false).help(help)
    }

    private struct Style: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(Theme.key)))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(Theme.edge), lineWidth: 1))
                .opacity(configuration.isPressed ? 0.6 : 1)
                .contentShape(Rectangle())
                .fixedSize()
        }
    }
}

// MARK: Tag field

/// The open note's tags. Return or leaving the field writes them to the frontmatter. ⌘T focuses it.
struct TagField: View {
    let note: Note
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Tags", text: $text, prompt: Text(""))
            .textFieldStyle(.plain)
            .foregroundStyle(Color(focused ? Theme.ink : Theme.soft))
            .tint(Color(.caret))
            .overlay(alignment: .leading) {
                if text.isEmpty { Text("Add tags").foregroundStyle(Color(Theme.soft)).allowsHitTesting(false).accessibilityHidden(true) }
            }
            .font(.sans(13))
            .focused($focused)
            .onSubmit { commit(); Store.shared.focusEditor.tick += 1 }
            .onChange(of: focused) { _, now in if !now { commit() } }
            .onChange(of: note.tags, initial: true) { if !focused { text = shown(note.tags) } }
            .onChange(of: Store.shared.focusTags) { focused = true }
    }

    private func shown(_ tags: [String]) -> String { tags.joined(separator: ", ") }

    private func commit() {
        var seen = Set<String>()
        let tags = text.split(whereSeparator: { $0 == " " || $0 == "," })
            .map { Frontmatter.normalize(String($0)) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
        if tags != note.tags { Store.shared.setTags(note.url, tags) }
        text = shown(tags)
    }
}

// MARK: Search field

/// An NSTextField, so arrows, Return and Esc reach the store before the field editor eats them.
struct SearchField: NSViewRepresentable {
    @Binding var text: String
    let focusTick: Int

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let f = Field()
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = Theme.sans(26)
        f.textColor = Theme.ink
        // The system's own hint is too pale.
        f.placeholderAttributedString = NSAttributedString(string: "Search or create", attributes: [.font: Theme.sans(26), .foregroundColor: Theme.soft])
        f.cell?.isScrollable = true
        f.cell?.wraps = false
        f.delegate = context.coordinator
        return f
    }

    func updateNSView(_ f: NSTextField, context: Context) {
        context.coordinator.parent = self
        if f.stringValue != text { f.stringValue = text }
        if context.coordinator.tick != focusTick {
            context.coordinator.tick = focusTick
            DispatchQueue.main.async {
                f.window?.makeFirstResponder(f)
                // Put the caret after the text instead of selecting it, so typing adds to a tag filter.
                if let editor = f.currentEditor() { editor.selectedRange = NSRange(location: (f.stringValue as NSString).length, length: 0) }
            }
        }
    }

    /// Gives the field an ink caret. The system draws it in its accent color.
    private final class Field: NSTextField {
        override class var cellClass: AnyClass? {
            get { Cell.self }
            set {}
        }

        final class Cell: NSTextFieldCell {
            override func setUpFieldEditorAttributes(_ text: NSText) -> NSText {
                let editor = super.setUpFieldEditorAttributes(text)
                (editor as? NSTextView)?.insertionPointColor = .caret
                return editor
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: SearchField
        /// -1 so the field takes focus at launch.
        var tick = -1
        init(_ parent: SearchField) { self.parent = parent }

        func controlTextDidChange(_ n: Notification) {
            guard let f = n.object as? NSTextField else { return }
            // A pasted line break would become part of a new note's filename.
            if f.stringValue.contains(where: \.isNewline) {
                f.stringValue = f.stringValue.split(whereSeparator: \.isNewline).joined(separator: " ")
            }
            parent.text = f.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            MainActor.assumeIsolated {
                let store = Store.shared
                switch selector {
                case #selector(NSResponder.moveDown(_:)): store.move(1)
                case #selector(NSResponder.moveUp(_:)): store.move(-1)
                case #selector(NSResponder.insertNewline(_:)):
                    if let url = store.selected { store.open(url) } else { store.create(store.query) }
                case #selector(NSResponder.cancelOperation(_:)): store.query = ""
                default: return false
                }
                return true
            }
        }
    }
}

/// Settings: the note font, from the families in ~/Library/Fonts.
struct SettingsView: View {
    @Bindable var store = Store.shared
    private let families = Theme.installedFamilies()

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("Note font").ink()
            Picker("Note font", selection: $store.noteFont) {
                ForEach(choices, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden()
            .frame(width: 220)
        }
        .padding(24)
        .background(Color(Theme.body))
    }

    /// OpenMono first. A family set by hand stays listed even when it lives elsewhere.
    private var choices: [String] {
        ["OpenMono"] + (families.contains(store.noteFont) || store.noteFont == "OpenMono" ? families : [store.noteFont] + families)
    }
}
