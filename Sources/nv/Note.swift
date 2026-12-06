import Foundation

/// One note: a `.md` or `.txt` file. The filename is the title; folders don't matter.
struct Note: Identifiable {
    let url: URL
    let title: String
    /// The whole file: `head` then `bodyText`.
    let text: String
    /// The frontmatter block, or "" when there is none.
    let head: String
    /// The text after the frontmatter, which the editor shows.
    let bodyText: String
    let modified: Date
    let tags: [String]
    /// `bodyText` as Characters, so search offsets map onto it directly.
    let body: [Character]
    let foldedTitle: [UInt32]
    let foldedBody: [UInt32]

    var id: URL { url }
    var isPrivate: Bool { tags.contains("private") }

    /// A note read from disk. Only here is the text split into frontmatter and body.
    init(url: URL, text: String, modified: Date) {
        let end = Frontmatter.block(text)?.upperBound ?? text.startIndex
        self.init(url: url, head: String(text[..<end]), body: String(text[end...]), modified: modified)
    }

    /// Edits keep `head` and `body` apart, so text typed in the editor never turns into frontmatter.
    init(url: URL, head: String, body: String, modified: Date) {
        self.url = url
        self.title = url.deletingPathExtension().lastPathComponent
        self.text = head + body
        self.head = head
        self.bodyText = body
        self.modified = modified
        self.tags = Frontmatter.tags(head)
        self.body = Array(body)
        self.foldedTitle = Matcher.fold(title)
        self.foldedBody = Matcher.fold(body)
    }

    func with(head: String? = nil, body: String? = nil, modified: Date? = nil) -> Note {
        Note(url: url, head: head ?? self.head, body: body ?? bodyText, modified: modified ?? self.modified)
    }
}

/// Tags live in YAML frontmatter as `tags: [a, b]`. Other frontmatter lines stay as they are.
enum Frontmatter {
    /// From the opening `---` line through the closing `---` line and its newline.
    static func block(_ text: String) -> Range<String.Index>? {
        guard text.hasPrefix("---\n") else { return nil }
        let after = text.index(text.startIndex, offsetBy: 4)
        var search = after
        while let r = text.range(of: "---", range: search..<text.endIndex) {
            let lineStart = r.lowerBound == after || text[text.index(before: r.lowerBound)] == "\n"
            let lineEnd = r.upperBound == text.endIndex || text[r.upperBound] == "\n"
            if lineStart, lineEnd {
                return text.startIndex..<(r.upperBound == text.endIndex ? r.upperBound : text.index(after: r.upperBound))
            }
            search = r.upperBound
        }
        return nil
    }

    static func tags(_ text: String) -> [String] {
        guard let b = block(text) else { return [] }
        let lines = text[b].split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let i = lines.firstIndex(where: { $0.hasPrefix("tags:") }) else { return [] }
        let rest = lines[i].dropFirst(5).trimmingCharacters(in: .whitespaces)
        let raw: [String]
        if rest.isEmpty {
            raw = lines[(i + 1)...].prefix { $0.trimmingCharacters(in: .whitespaces).hasPrefix("- ") }
                .map { String($0.trimmingCharacters(in: .whitespaces).dropFirst(2)) }
        } else {
            raw = rest.trimmingCharacters(in: CharacterSet(charactersIn: "[]")).split(separator: ",").map(String.init)
        }
        return raw.map(normalize).filter { !$0.isEmpty }
    }

    /// `text` with its tags replaced, adding a frontmatter block when there is none.
    static func setting(_ tags: [String], in text: String) -> String {
        let line = "tags: [\(tags.map(normalize).joined(separator: ", "))]"
        guard let b = block(text) else { return "---\n\(line)\n---\n" + text }
        var lines = text[b].split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        if let i = lines.firstIndex(where: { $0.hasPrefix("tags:") }) {
            var end = i + 1
            while end < lines.count, lines[end].trimmingCharacters(in: .whitespaces).hasPrefix("- ") { end += 1 }
            lines.replaceSubrange(i..<end, with: [line])
        } else {
            lines.insert(line, at: 1)
        }
        return lines.joined(separator: "\n") + text[b.upperBound...]
    }

    static func normalize(_ tag: String) -> String {
        tag.trimmingCharacters(in: CharacterSet(charactersIn: " \"'#")).lowercased().replacingOccurrences(of: " ", with: "-")
    }
}
