# CLAUDE.md — nv

SwiftUI and AppKit, no dependencies. See README.md for keys and setup.

## Layout

- `Sources/nv/main.swift` — app delegate, window, menu, ⌥Space hotkey
- `Sources/nv/Store.swift` — notes in memory, scan and FSEvents watch, debounced saves, create, trash, selection
- `Sources/nv/Note.swift` — `Note` and `Frontmatter` (tags as `tags: [a, b]`)
- `Sources/nv/Matcher.swift` — search: fzf-style fuzzy titles, word-start text matches, `#tag` filters, snippets
- `Sources/nv/Editor.swift` — the NSTextView editor and its Markdown styler
- `Sources/nv/Views.swift` — tag panel (⌥⌘S), search field, results, footer with the tag field, status and buttons
- `Sources/nv/Tagger.swift` — Claude tagging over the Messages API, Keychain key
- `Theme.swift` — color and font tokens, plus the highlighter
- `assets/fonts/` — the OpenMono faces nv uses, and their license
- `assets/screenshot.png` — README shot of a made-up notes folder, taken with `NV_APPEARANCE=light` and `-showTags YES`
- `assets/icon.svg` — icon source: Phosphor note-pencil on its pale coral plate, made with the hardware-ui scripts. `assets/icon.png` is its 1024 px render, which `install.sh` turns into the icns

## Rules

- The repo is public. Tests and screenshots use made-up notes, never real ones.
- The default folder is `~/Documents/Notes`. Pascal's Mac points `defaults` key `folder` at `~/Files/Notes`.
- The filename is the title. Folders are ignored: nv reads `.md` and `.txt` recursively and creates new notes at the top level.
- Notes are plain files that other apps, Claude and sync also edit. Never hold a format nv alone understands, and keep tags in frontmatter.
- A note with unsaved edits keeps its in-memory text across rescans. A failed write stays dirty. Don't loosen either; both protect text.
- Highlighter yellow marks matched letters and nothing else.
- Tagging sends note text to Anthropic. Notes tagged `private` are never sent, and the bulk command asks first. Keep both.
- Test UI against a copy of the notes: `open .build/bundle.noindex/nv.app --args -folder /path/to/copy`. `NV_APPEARANCE=light|dark` pins the theme.
- Note text is OpenMono by default, 64 characters wide (`TextView.measure`). It ships in the app from `assets/fonts` (OFL). Settings (⌘,) switches it to any family in `~/Library/Fonts`. `defaults` key `font` holds the family name.
- Everything around the note follows the hardware-ui quiet form: Akkurat in sentence case, warm greys, space instead of lines. Akkurat is a paid font, so it never goes into the repo, and Macs without it get the system font. The tag panel and buttons copy Dodo's. The panel shows no counts. Untagged sits last, with a dot in the margin while it holds something, and shows only then or while it is open. It stays in view when the tags scroll. Every panel has a button that opens it.
- The editor shows only the text after the frontmatter. `Note` splits head and body once, on read, so typed text never turns into frontmatter. Tags are edited in the footer.
