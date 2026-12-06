# nv

![nv with the tag panel open](assets/screenshot.png)

nv is a small macOS notes app in the spirit of [Notational Velocity](https://notational.net). It has one window, one search field, and a folder of plain Markdown files. You type, and nv either finds the note or makes it. There are no folders to file into, no titles to fill in and no sync service, so the notes stay ordinary text files that any other app can read.

## How it works

- **Search or create.** Type to search every note. Titles match fuzzily, so `clm gear` finds "Climbing Gear", and text matches by word start. ↩ opens the selected note, or creates one titled with what you typed when nothing matches. ⌘↩ always creates.
- **Keyboard first.** ↑ ↓ move through results. Esc goes from the note back to the search field, and clears it there. ⌥Space shows or hides nv from anywhere.
- **Plain files.** The filename is the title. nv reads `.md` and `.txt` files in the folder and its subfolders, saves as you type, and picks up changes that other apps, scripts or sync make.
- **Markdown.** Headings, bold, italic, inline code, links, lists, quotes and tables are styled as you write. ⌘B, ⌘I and ⌘K wrap the selection, and ⌘-click opens a link.
- **Tags.** Tags live in the file's frontmatter as `tags: [a, b]`. The editor hides the frontmatter. The footer shows the note's tags, and you click there to edit them. `#tag` in the search field filters by tag, and so does the tag panel (⌥⌘S).
- **Rename and trash.** ⌘R renames the note's file and its `# Title` line. ⇧⌘⌫ moves the note to the Trash.
- **Claude tagging (optional).** Note ▸ Tag Untagged Notes… (⇧⌘T) has Claude tag every note without tags, picking from the tags you already use. A note you edit gets tagged when you leave it. Notes tagged `private` are never sent.

## Install

Requirements: macOS 15 Sequoia or later, on Apple Silicon or Intel.

1. Download `nv-<version>.zip` from [GitHub Releases](https://github.com/pfinette/nv/releases).
2. Unzip it and move `nv.app` to `/Applications`.
3. Open it once as described below.

The app is not signed with an Apple Developer ID or notarized, so macOS blocks it the first time. On macOS 15 Sequoia and later, right-click → Open no longer bypasses this. Use one of these instead:

- **System Settings.** Open the app once and dismiss the warning. Go to System Settings → Privacy & Security, scroll to the Security section, and click **Open Anyway** next to nv. Confirm with your password.
- **Terminal.** Remove the quarantine flag that macOS added when you downloaded the zip:

  ```sh
  xattr -dr com.apple.quarantine /Applications/nv.app
  ```

Either step is needed only once. Building from source avoids it entirely.

## Setup

Notes live in `~/Documents/Notes`, which nv creates on first launch. To use another folder, quit nv and run:

```sh
defaults write local.nv folder ~/path/to/notes
```

Tagging needs an Anthropic API key in the Keychain. This prompts for the key, so it never lands in your shell history:

```sh
security add-generic-password -U -s local.nv -a anthropic -w
```

macOS asks once whether nv may read it. Choose Always Allow. Without a key everything else works, and tagging reports that the key is missing. Tagging sends each note's title and text to Anthropic's API.

## Build

Requires Xcode or the Command Line Tools with Swift 6.

```sh
./install.sh              # builds a universal app and installs it
./install.sh --build-only # stops at .build/bundle.noindex/nv.app
./install.sh --zip        # writes .build/nv-<version>.zip for a release
swift test                # search, frontmatter, styling and rename tests
```

`install.sh` installs to `/Applications/Werkzeuge`. Set `APPS_DIR` to install somewhere else.

## Credits

nv owes its idea, its name and its single search field to Zachary Schneirov's [Notational Velocity](https://notational.net), and to Brett Terpstra's nvALT, which kept that idea going. It shares no code with either.

## License

MIT. No dependencies beyond Apple's frameworks. The bundled OpenMono font is under the SIL Open Font License 1.1 (`assets/fonts/OFL.txt`).
