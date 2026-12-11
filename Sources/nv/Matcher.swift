import Foundation

/// One search result. `titleHits` are matched positions in the title. Text matches carry a snippet.
struct Hit: Identifiable {
    let note: Note
    let inTitle: Bool
    let titleHits: [Int]
    let snippet: (text: String, hits: [Int])?
    let score: Int
    var id: URL { note.url }
}

// Search. Every word of the query must match. A word matches the title fuzzily, scored the way
// fzf scores, or else the text at the start of a word. `#tag` words filter by tag prefix, and
// `#untagged` keeps the notes without tags.
// Title matches rank first by score; text matches follow, newest first.

enum Matcher {
    static let untagged = "untagged"

    static func search(_ query: String, in notes: [Note]) -> [Hit] {
        let parts = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let tags = parts.filter { $0.hasPrefix("#") }.map { Frontmatter.normalize($0) }.filter { !$0.isEmpty }
        let words = parts.filter { !$0.hasPrefix("#") }.map(fold)
        let pool = notes.filter { n in
            tags.allSatisfy { t in t == untagged ? n.tags.isEmpty : n.tags.contains { $0.hasPrefix(t) } }
        }

        guard !words.isEmpty else {
            return pool.sorted { $0.modified > $1.modified }
                .map { Hit(note: $0, inTitle: true, titleHits: [], snippet: nil, score: 0) }
        }

        var hits: [Hit] = []
        for n in pool {
            var score = 0, titleHits: [Int] = [], inTitle = true, snippet: (String, [Int])?
            var matched = true
            for w in words {
                if let f = fuzzy(w, n.foldedTitle) {
                    score += f.score
                    titleHits += f.hits
                } else if let at = wordStart(w, in: n.foldedBody) {
                    inTitle = false
                    if snippet == nil { snippet = Self.snippet(n.body, at: at, length: w.count) }
                } else {
                    matched = false
                    break
                }
            }
            if matched { hits.append(Hit(note: n, inTitle: inTitle, titleHits: titleHits, snippet: inTitle ? nil : snippet, score: score)) }
        }
        return hits.sorted { a, b in
            if a.inTitle != b.inTitle { return a.inTitle }
            if a.inTitle, a.score != b.score { return a.score > b.score }
            if a.inTitle, a.note.foldedTitle.count != b.note.foldedTitle.count { return a.note.foldedTitle.count < b.note.foldedTitle.count }
            return a.note.modified > b.note.modified
        }
    }

    /// Lowercase, accents off, curly quotes straight. One scalar value per Character, so positions line up
    /// with the Characters and comparing is integer work.
    static func fold(_ s: String) -> [UInt32] {
        s.map { c in
            if let a = c.asciiValue { return UInt32(a >= 65 && a <= 90 ? a + 32 : a) }
            switch c {
            case "’", "‘": return 39
            case "“", "”": return 34
            default:
                let f = String(c).lowercased().folding(options: .diacriticInsensitive, locale: nil)
                return (f.unicodeScalars.first ?? c.unicodeScalars.first!).value
            }
        }
    }

    /// A letter or digit, so the next one doesn't start a word.
    @inline(__always) static func isAlnum(_ v: UInt32) -> Bool {
        if v < 128 { return (v >= 48 && v <= 57) || (v >= 97 && v <= 122) || (v >= 65 && v <= 90) }
        guard let s = Unicode.Scalar(v) else { return false }
        return s.properties.isAlphabetic || s.properties.numericType != nil
    }

    /// fzf-style score of `q` in `t` and the matched positions, or nil when `q` isn't a subsequence of `t`.
    /// Each match earns 16, a match at a word start earns 8 more (16 for the first letter of the query),
    /// a match right after the previous one earns 4, and a gap costs 3 plus 1 per extra skipped letter.
    static func fuzzy(_ q: [UInt32], _ t: [UInt32]) -> (score: Int, hits: [Int])? {
        let m = q.count, n = t.count
        guard m > 0, m <= n else { return nil }
        // Most titles don't hold the query at all. Rejecting them first skips the tables below.
        var found = 0
        for c in t where c == q[found] {
            found += 1
            if found == m { break }
        }
        guard found == m else { return nil }

        // Row i holds the best score for q[0...i] ending at each position of t.
        let none = Int.min / 2
        var score = [Int](repeating: none, count: m * n)
        var from = [Int](repeating: -1, count: m * n)
        for i in 0..<m {
            for j in i..<n where t[j] == q[i] {
                let bonus = j == 0 || !isAlnum(t[j - 1]) ? 8 : 0
                if i == 0 {
                    score[j] = 16 + bonus * 2
                    continue
                }
                let prev = (i - 1) * n
                for k in (i - 1)..<j where score[prev + k] > none {
                    let gap = j - k - 1
                    let s = score[prev + k] + 16 + bonus + (gap == 0 ? 4 : -3 - (gap - 1))
                    if s > score[i * n + j] {
                        score[i * n + j] = s
                        from[i * n + j] = k
                    }
                }
            }
        }
        let last = (m - 1) * n
        guard let end = (0..<n).max(by: { score[last + $0] < score[last + $1] }), score[last + end] > none else { return nil }
        var hits = [end], j = end
        for i in stride(from: m - 1, to: 0, by: -1) {
            j = from[i * n + j]
            hits.append(j)
        }
        return (score[last + end], hits.reversed())
    }

    /// The first place `w` starts a word in `t`.
    static func wordStart(_ w: [UInt32], in t: [UInt32]) -> Int? {
        guard !w.isEmpty, w.count <= t.count else { return nil }
        for i in 0...(t.count - w.count) where t[i] == w[0] && (i == 0 || !isAlnum(t[i - 1])) {
            if t[i..<(i + w.count)].elementsEqual(w) { return i }
        }
        return nil
    }

    /// About 80 characters of `body` around a match, on one line, with the match's positions in it.
    static func snippet(_ body: [Character], at: Int, length: Int) -> (text: String, hits: [Int]) {
        let lo = max(0, at - 24), hi = min(body.count, at + length + 56)
        let lead = lo > 0 ? "…" : ""
        let text = lead + String(body[lo..<hi].map { $0.isNewline ? " " : $0 })
        let start = lead.count + at - lo
        return (text, Array(start..<(start + length)))
    }
}
