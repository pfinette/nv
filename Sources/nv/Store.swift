import AppKit
import CoreServices
import Observation

/// All notes in memory, the query and its hits, the selection, and saving.
@MainActor @Observable
final class Store {
    static let shared = Store()

    /// `defaults write local.nv folder <path>` points nv elsewhere.
    let root = URL(fileURLWithPath: ((UserDefaults.standard.string(forKey: "folder") ?? "~/Documents/Notes") as NSString).expandingTildeInPath, isDirectory: true).standardizedFileURL

    private(set) var notes: [Note] = []
    private(set) var hits: [Hit] = []
    var selected: URL? {
        didSet { if oldValue != selected, let old = oldValue { left(old) } }
    }
    var query = "" {
        didSet {
            // Typing on narrows the last results, so only notes that still match are searched again.
            let narrowing = searched.map { query.hasPrefix($0) } ?? false
            hits = Matcher.search(query, in: narrowing ? hits.map(\.note) : notes)
            searched = query
            selected = hits.first?.id
        }
    }
    /// Status words for the footer: tagging progress or the last error.
    var status: String?
    /// The tag panel, hidden until ⌥⌘S shows it.
    var showTags = UserDefaults.standard.bool(forKey: "showTags") {
        didSet { UserDefaults.standard.set(showTags, forKey: "showTags") }
    }
    /// The note font family, picked in Settings. The editor rebuilds when it changes.
    var noteFont = Theme.noteFamily {
        didSet {
            Theme.noteFamily = noteFont
            if noteFont == "OpenMono" { UserDefaults.standard.removeObject(forKey: "font") } else { UserDefaults.standard.set(noteFont, forKey: "font") }
        }
    }
    /// Bumped to move focus. The views watch them.
    var focusSearch = 0
    var focusEditor = (tick: 0, atEnd: false)
    var focusTags = 0

    /// Edited and not yet written.
    private var dirty: Set<URL> = []
    /// Edited this session, so worth tagging when left.
    private var edited: Set<URL> = []
    private var saveTask: Task<Void, Never>?
    /// The query `hits` answers for the current notes, or nil once the notes changed.
    private var searched: String?
    private var stream: FSEventStreamRef?

    var current: Note? { selected.flatMap { url in notes.first { $0.url == url } } }

    var hasUntagged: Bool { notes.contains { $0.tags.isEmpty } }

    /// Lists the notes without tags, so files dropped into the folder can be tagged.
    func showUntagged() {
        query = "#\(Matcher.untagged) "
        focusSearch += 1
    }

    var tags: [String] { Set(notes.flatMap(\.tags)).sorted() }

    func start() {
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        scan()
        selected = hits.first?.id
        watch()
    }

    // MARK: Reading

    /// Rereads files whose modification date changed. A note with unsaved edits keeps its text.
    func scan() {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isRegularFileKey]
        guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants]) else {
            status = "Can't read \(root.path)"
            return
        }
        let old = Dictionary(notes.map { ($0.url, $0) }, uniquingKeysWith: { a, _ in a })
        var found: [Note] = []
        var reread = false
        for case let url as URL in e where ["md", "txt"].contains(url.pathExtension.lowercased()) {
            let url = url.standardizedFileURL
            let v = try? url.resourceValues(forKeys: Set(keys))
            guard v?.isRegularFile == true, let mod = v?.contentModificationDate else { continue }
            if let n = old[url], dirty.contains(url) || n.modified == mod {
                found.append(n)
            } else if let text = try? String(contentsOf: url, encoding: .utf8) {
                found.append(Note(url: url, text: text, modified: mod))
                reread = true
            }
        }
        // nv's own saves come back here too. Leave the views alone when nothing changed.
        guard reread || found.map(\.url) != notes.map(\.url) else { return }
        notes = found
        refresh()
    }

    func refresh() {
        hits = Matcher.search(query, in: notes)
        searched = query
    }

    /// FSEvents on the folder, so edits from other apps, Claude or sync show up.
    private func watch() {
        stream = FSEventStreamCreate(nil, { _, _, _, _, _, _ in
            MainActor.assumeIsolated { Store.shared.scan() }
        }, nil, [root.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.3, FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone))
        guard let stream else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }

    // MARK: Writing

    /// Replaces the text after the frontmatter, as typed in the editor.
    func update(_ url: URL, body: String) {
        change(url) { $0.with(body: body) }
    }

    func setTags(_ url: URL, _ tags: [String]) {
        change(url) { $0.with(head: Frontmatter.setting(tags, in: $0.head)) }
        saveAll()
    }

    private func change(_ url: URL, _ edit: (Note) -> Note) {
        guard let i = notes.firstIndex(where: { $0.url == url }) else { return }
        let n = edit(notes[i])
        guard n.text != notes[i].text else { return }
        notes[i] = n
        searched = nil
        dirty.insert(url)
        edited.insert(url)
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.saveAll()
        }
    }

    /// Writes every dirty note. A failed write stays dirty, so its text is never dropped.
    func saveAll() {
        guard !dirty.isEmpty else { return }
        for url in dirty {
            guard let i = notes.firstIndex(where: { $0.url == url }) else { dirty.remove(url); continue }
            do {
                try notes[i].text.write(to: url, atomically: true, encoding: .utf8)
                let mod = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                notes[i] = notes[i].with(modified: mod ?? Date())
                dirty.remove(url)
            } catch {
                status = "Couldn't save \(notes[i].title): \(error.localizedDescription)"
            }
        }
        refresh()
    }

    /// Creates a note from the search field, which gets the caret when it's empty.
    func newNote() {
        focusSearch += 1
        create(query)
    }

    /// Opens the note titled `title`, creating it first if it doesn't exist. `#tag` words are left out.
    func create(_ title: String) {
        let name = Self.filename(title.split(separator: " ").filter { !$0.hasPrefix("#") }.joined(separator: " "))
        guard !name.isEmpty, !name.hasPrefix(".") else { return }
        if let existing = notes.first(where: { $0.title.caseInsensitiveCompare(name) == .orderedSame }) {
            return open(existing.url)
        }
        let url = root.appendingPathComponent(name + ".md").standardizedFileURL
        do {
            try "# \(name)\n\n".write(to: url, atomically: true, encoding: .utf8)
        } catch {
            status = "Couldn't create \(name): \(error.localizedDescription)"
            return
        }
        scan()
        open(url, atEnd: true)
    }

    /// Renames the note's file, and its `# Title` line if that still names the old title.
    func rename(_ url: URL, to title: String) {
        let name = Self.filename(title)
        guard let note = notes.first(where: { $0.url == url }), !name.isEmpty, !name.hasPrefix("."), name != note.title else { return }
        if notes.contains(where: { $0.url != url && $0.title.caseInsensitiveCompare(name) == .orderedSame }) {
            status = "A note named \(name) already exists"
            return
        }
        let heading = "# " + note.title
        if note.bodyText == heading || note.bodyText.hasPrefix(heading + "\n") {
            change(url) { $0.with(body: "# " + name + $0.bodyText.dropFirst(heading.count)) }
        }
        saveAll()
        let new = url.deletingLastPathComponent().appendingPathComponent(name + "." + url.pathExtension).standardizedFileURL
        do {
            try FileManager.default.moveItem(at: url, to: new)
        } catch {
            status = "Couldn't rename \(note.title): \(error.localizedDescription)"
            return
        }
        if edited.remove(url) != nil { edited.insert(new) }
        scan()
        open(new)
    }

    /// A title as a filename: one line, with `/` and `:` turned into `-`.
    private static func filename(_ title: String) -> String {
        title.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
    }

    func open(_ url: URL, atEnd: Bool = false) {
        selected = url
        focusEditor = (focusEditor.tick + 1, atEnd)
    }

    func trashSelected() {
        guard let url = selected else { return }
        saveAll()
        let next = hits.drop { $0.id != url }.dropFirst().first?.id ?? hits.first { $0.id != url }?.id
        NSWorkspace.shared.recycle([url]) { _, error in
            Task { @MainActor in
                if let error { Store.shared.status = "Couldn't move to Trash: \(error.localizedDescription)" }
                Store.shared.scan()
                Store.shared.selected = next
            }
        }
    }

    func move(_ step: Int) {
        guard !hits.isEmpty else { return }
        let i = hits.firstIndex { $0.id == selected } ?? -step
        selected = hits[max(0, min(hits.count - 1, i + step))].id
    }

    /// Leaving a note saves it, and tags it if it was edited and has no tags yet.
    private func left(_ url: URL) {
        saveAll()
        guard edited.contains(url), let n = notes.first(where: { $0.url == url }), n.tags.isEmpty, !n.text.isEmpty else { return }
        edited.remove(url)
        Task { await Tagger.tag(url) }
    }
}
