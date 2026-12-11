import AppKit
import SwiftUI

// An optional tag panel, then the screen: search field on top, results and editor side by side,
// tags and status at the bottom.

struct RootView: View {
    let store = Store.shared

    var body: some View {
        HStack(spacing: 0) {
            if store.showTags {
                SidePanel()
                    .frame(width: 184)
                Color(Theme.panelEdge).frame(width: 1)
            }
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    SearchField(text: Bindable(store).query, focusTick: store.focusSearch)
                    Text(count).font(.mono(11.5)).foregroundStyle(Color(Theme.screenDim))
                }
                // Without the panel, the field starts clear of the traffic lights.
                .padding(.leading, store.showTags ? 22 : 84).padding(.trailing, 22)
                .frame(height: 64)
                Color(Theme.rowLine).frame(height: 1)
                HStack(spacing: 0) {
                    ResultList()
                        .frame(width: 300)
                    Color(Theme.rowLine).frame(width: 1)
                    if let note = store.current {
                        NoteEditor(note: note, focus: store.focusEditor)
                    } else {
                        Text(newTitle.isEmpty ? "No notes" : "↩ creates “\(newTitle)”")
                            .font(.sans(14)).foregroundStyle(Color(Theme.screenFaint))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                Color(Theme.rowLine).frame(height: 1)
                Footer()
                    .frame(height: 40)
            }
            .background(Color(Theme.screen))
        }
        .ignoresSafeArea()
    }

    private var newTitle: String {
        store.query.split(separator: " ").filter { !$0.hasPrefix("#") }.joined(separator: " ")
    }

    private var count: String {
        store.query.isEmpty ? "\(store.notes.count)" : "\(store.hits.count) of \(store.notes.count)"
    }
}

// MARK: Side panel

struct SidePanel: View {
    let store = Store.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("TAGS").font(.din(10.5)).tracking(1.3).foregroundStyle(Color(Theme.dimLabel))
                .padding(.horizontal, 16).padding(.bottom, 6)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    row("All notes", store.notes.count, on: activeTags.isEmpty) { setTag(nil) }
                    if store.untaggedCount > 0 {
                        row("Untagged", store.untaggedCount, on: activeTags == [Matcher.untagged]) { store.showUntagged() }
                    }
                    ForEach(store.tagCounts, id: \.tag) { t in
                        row(t.tag, t.count, on: activeTags.contains(t.tag)) { setTag(t.tag) }
                    }
                }
            }
            .scrollIndicators(.never)
        }
        .padding(.top, 52)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color(Theme.panel))
    }

    private var activeTags: [String] {
        store.query.split(separator: " ").filter { $0.hasPrefix("#") }.map { Frontmatter.normalize(String($0)) }
    }

    private func setTag(_ tag: String?) {
        store.query = tag.map { "#\($0) " } ?? ""
        store.focusSearch += 1
    }

    private func row(_ title: String, _ n: Int, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).font(.sans(13, on ? .semibold : .regular)).lineLimit(1)
                Spacer()
                Text("\(n)").font(.mono(10.5)).foregroundStyle(Color(Theme.screenFaint))
            }
            .foregroundStyle(Color(Theme.screenText))
            .padding(.horizontal, 16).padding(.vertical, 3)
            .background(on ? Color(Theme.rowHi) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
                            Text("In the text")
                                .font(.sans(11.5)).foregroundStyle(Color(Theme.screenFaint))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 4)
                        }
                        ResultRow(hit: hit, selected: hit.id == store.selected)
                            .id(hit.id)
                            // One gesture, so a single click selects at once instead of waiting out a double click.
                            .onTapGesture {
                                if NSApp.currentEvent?.clickCount == 2 { store.open(hit.id) } else { store.selected = hit.id }
                            }
                    }
                }
            }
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
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(marked(hit.note.title, hit.titleHits)).font(.sans(14)).lineLimit(1)
                Spacer(minLength: 8)
                Text(age(hit.note.modified)).font(.mono(11)).foregroundStyle(Color(Theme.screenDim))
            }
            if let s = hit.snippet {
                Text(marked(s.text, s.hits)).font(.sans(12)).foregroundStyle(Color(Theme.screenDim)).lineLimit(1)
            } else if !hit.note.tags.isEmpty {
                Text(hit.note.tags.map { "#" + $0 }.joined(separator: "  ")).font(.sans(12))
                    .foregroundStyle(Color(Theme.screenDim)).lineLimit(1)
            }
        }
        .foregroundStyle(Color(Theme.screenText))
        .padding(.leading, 22).padding(.trailing, 18).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? Color(Theme.rowSel) : .clear)
        .overlay(alignment: .leading) { if selected { Color(Theme.screenText).frame(width: 3) } }
        .overlay(alignment: .bottom) { Color(Theme.rowLine).frame(height: 1) }
        .contentShape(Rectangle())
    }

    /// `s` with the letters at `hits` on highlighter yellow.
    private func marked(_ s: String, _ hits: [Int]) -> AttributedString {
        var a = AttributedString(s)
        let chars = a.characters
        for h in hits where h < chars.count {
            let i = chars.index(chars.startIndex, offsetBy: h)
            a[i..<chars.index(after: i)].backgroundColor = Color(Theme.highlight)
        }
        return a
    }

    private func age(_ d: Date) -> String {
        let s = max(0, Date().timeIntervalSince(d))
        switch s {
        case ..<3600: return "\(Int(s / 60))m"
        case ..<86400: return "\(Int(s / 3600))h"
        case ..<(86400 * 14): return "\(Int(s / 86400))d"
        case ..<(86400 * 60): return "\(Int(s / 604800))w"
        case ..<(86400 * 365): return "\(Int(s / 2_592_000))mo"
        default: return "\(Int(s / 31_536_000))y"
        }
    }
}

// MARK: Footer

struct Footer: View {
    let store = Store.shared

    var body: some View {
        HStack(spacing: 14) {
            if let note = store.current {
                TagField(note: note).id(note.url)
            }
            Spacer()
            if let status = store.status {
                Text(status).font(.sans(12.5)).foregroundStyle(Color(Theme.screenDim)).lineLimit(1)
            }
            Text("⌘↩ NEW   ⌘L SEARCH   ESC BACK").font(.din(10.5)).tracking(1.2).foregroundStyle(Color(Theme.screenFaint))
        }
        .padding(.horizontal, 22)
    }
}

// MARK: Tag field

/// The open note's tags as `#words`. Return or leaving the field writes them to the frontmatter. ⌘T focuses it.
struct TagField: View {
    let note: Note
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Add tags", text: $text)
            .textFieldStyle(.plain)
            .font(.mono(12))
            .foregroundStyle(Color(Theme.screenDim))
            .focused($focused)
            .onSubmit { commit(); Store.shared.focusEditor.tick += 1 }
            .onChange(of: focused) { _, now in if !now { commit() } }
            .onChange(of: note.tags, initial: true) { if !focused { text = shown } }
            .onChange(of: Store.shared.focusTags) { focused = true }
    }

    private var shown: String { note.tags.map { "#" + $0 }.joined(separator: " ") }

    private func commit() {
        var seen = Set<String>()
        let tags = text.split(whereSeparator: { $0 == " " || $0 == "," })
            .map { Frontmatter.normalize(String($0)) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
        if tags != note.tags { Store.shared.setTags(note.url, tags) }
        text = tags.map { "#" + $0 }.joined(separator: " ")
    }
}

// MARK: Search field

/// An NSTextField, so arrows, Return and Esc reach the store before the field editor eats them.
struct SearchField: NSViewRepresentable {
    @Binding var text: String
    let focusTick: Int

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let f = NSTextField()
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = Theme.sans(24, .medium)
        f.textColor = Theme.screenText
        f.placeholderString = "Search or create"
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
