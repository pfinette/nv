import AppKit
import Security

// Tags from Claude. One Messages API call per note, answering in JSON that names tags from the
// vocabulary: the starting list plus every tag in use.
// Notes tagged `private` are never sent. The API key lives in the Keychain (see README).

@MainActor
enum Tagger {
    static let model = "claude-opus-5-6"
    private static var running = false

    /// The tags Claude starts from. A tag added by hand to any note joins them.
    nonisolated static let seed = [
        "podcast", "newsletter", "book-writing", "leadership", "innovation", "business-strategy",
        "artificial-intelligence", "cybersecurity", "bookkeeping", "quotes", "travel", "restaurants",
        "climbing", "outdoor-gear", "shopping", "cars", "audio", "photography", "home-maintenance",
        "personal", "personal-care", "software-setup", "command-line",
    ]

    /// The tags Claude may pick. Never `private`: only a person decides what stays off the API.
    nonisolated static func vocabulary(_ notes: [Note]) -> [String] {
        Set(seed + notes.flatMap(\.tags)).subtracting(["private"]).sorted()
    }

    /// Tags one note from the vocabulary.
    static func tag(_ url: URL) async {
        let store = Store.shared
        guard let note = store.notes.first(where: { $0.url == url }), !note.isPrivate else { return }
        do {
            let tags = try await pick(note, from: vocabulary(store.notes))
            if !tags.isEmpty { store.setTags(url, tags) }
        } catch {
            store.status = "Tagging failed: \(error.localizedDescription)"
        }
    }

    /// Tags every untagged note except the one open. Asks first, since it sends the notes to Anthropic.
    static func tagAll() async {
        let store = Store.shared
        guard !running else { return }
        let todo = store.notes.filter { $0.tags.isEmpty && $0.url != store.selected }
        guard !todo.isEmpty else { store.status = "Every note has tags"; return }

        let alert = NSAlert()
        alert.messageText = "Tag \(todo.count) notes with Claude?"
        alert.informativeText = "nv sends each note's text to Anthropic. Notes tagged private are never sent, so tag those first."
        alert.addButton(withTitle: "Tag \(todo.count) notes")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        running = true
        defer { running = false }
        do {
            let vocab = vocabulary(store.notes)
            for (i, note) in todo.enumerated() {
                store.status = "Tagging \(i + 1) of \(todo.count)"
                let tags = try await pick(note, from: vocab)
                if !tags.isEmpty { store.setTags(note.url, tags) }
            }
            store.status = nil
        } catch {
            store.status = "Tagging stopped: \(error.localizedDescription)"
        }
    }

    // MARK: Prompts

    private static let system = "You organize a personal notes collection with topic tags. Tags are lowercase, one or two words joined by a hyphen, and name what a note is about, not its format."

    /// 1 to 4 tags for `note`, from `vocab`.
    private static func pick(_ note: Note, from vocab: [String]) async throws -> [String] {
        let user = "Pick 1 to 4 tags for this note from the vocabulary. Prefer fewer, better tags.\n\nTitle: \(note.title)\n\n<note>\n\(String(note.body))\n</note>"
        return Array(try await ask(user, enumValues: vocab).map(Frontmatter.normalize).prefix(4))
    }

    // MARK: API

    private struct APIError: LocalizedError {
        let errorDescription: String?
    }

    /// One Messages API call whose answer is `{"tags": [...]}`, limited to `enumValues`.
    private static func ask(_ user: String, enumValues: [String]) async throws -> [String] {
        guard let key = apiKey() else { throw APIError(errorDescription: "no API key in the Keychain (see README)") }
        let schema: [String: Any] = [
            "type": "object",
            "properties": ["tags": ["type": "array", "items": ["type": "string", "enum": enumValues]]],
            "required": ["tags"],
            "additionalProperties": false,
        ]
        let body: [String: Any] = [
            "model": model,
            "max_tokens": 4096,
            "system": system,
            "messages": [["role": "user", "content": user]],
            "output_config": ["effort": "low", "format": ["type": "json_schema", "schema": schema]],
            // On a refusal the API reruns the request on a fallback model.
            "fallbacks": "default",
        ]
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        req.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: req)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            let message = (json["error"] as? [String: Any])?["message"] as? String
            throw APIError(errorDescription: message ?? "HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)")
        }
        switch json["stop_reason"] as? String {
        case "refusal": return []
        case "schema_enforcement_failed": throw APIError(errorDescription: "Claude's answer didn't match the tag format, try again")
        default: break
        }
        let blocks = json["content"] as? [[String: Any]] ?? []
        guard let text = blocks.first(where: { $0["type"] as? String == "text" })?["text"] as? String,
              let answer = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
              let tags = answer["tags"] as? [String]
        else { throw APIError(errorDescription: "unexpected answer from the API") }
        return tags
    }

    /// The generic password `local.nv` / `anthropic`.
    private static func apiKey() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "local.nv",
            kSecAttrAccount as String: "anthropic",
            kSecReturnData as String: true,
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
