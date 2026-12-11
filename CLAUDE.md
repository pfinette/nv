# CLAUDE.md — nv

SwiftUI and AppKit, no dependencies. See README.md for keys and setup.

## Layout

- `Sources/nv/main.swift` — app delegate, window, menu, ⌥Space hotkey
- `Sources/nv/Store.swift` — notes in memory, scan and FSEvents watch, debounced saves, create, trash, selection
- `Sources/nv/Note.swift` — `Note` and `Frontmatter` (tags as `tags: [a, b]`)
- `Sources/nv/Matcher.swift` — search: fzf-style fuzzy titles, word-start text matches, `#tag` filters, snippets
- `Sources/nv/Editor.swift` — the NSTextView editor and its Markdown styler
- `Sources/nv/Views.swift` — tag panel (⌥⌘S), search field, results, footer with the tag field
- `Sources/nv/Tagger.swift` — Claude tagging over the Messages API, Keychain key
- `Theme.swift` — color and font tokens, plus the highlighter
- `assets/fonts/` — the OpenMono faces nv uses, and their license
- `assets/screenshot.png` — README shot of a made-up notes folder, taken with `NV_APPEARANCE=light` and `-showTags YES`
- `assets/icon.svg` — icon source: Phosphor note-pencil on the warm grey face, made with the hardware-ui scripts. `assets/icon.png` is its 1024 px render, which `install.sh` turns into the icns

## Rules

- The repo is public. Tests and screenshots use made-up notes, never real ones.
- The default folder is `~/Documents/Notes`. Pascal's Mac points `defaults` key `folder` at `~/Files/Notes`.
- The filename is the title. Folders are ignored: nv reads `.md` and `.txt` recursively and creates new notes at the top level.
- Notes are plain files that other apps, Claude and sync also edit. Never hold a format nv alone understands, and keep tags in frontmatter.
- A note with unsaved edits keeps its in-memory text across rescans. A failed write stays dirty. Don't loosen either; both protect text.
- Highlighter yellow marks matched letters and nothing else.
- Tagging sends note text to Anthropic. Notes tagged `private` are never sent, and the bulk command asks first. Keep both.
- Test UI against a copy of the notes: `open .build/bundle.noindex/nv.app --args -folder /path/to/copy`. `NV_APPEARANCE=light|dark` pins the theme.
- Note text is OpenMono, everything around it the system font, labels DIN Alternate. OpenMono ships in the app from `assets/fonts` (OFL). DIN comes with macOS.
- The editor shows only the text after the frontmatter. `Note` splits head and body once, on read, so typed text never turns into frontmatter. Tags are edited in the footer.
