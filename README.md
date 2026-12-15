# nv

> I built nv for my own use. It has no releases, no support and no roadmap. Fork it freely.

![nv with the tag panel open](assets/screenshot.png)

nv is a small macOS notes app in the spirit of [Notational Velocity](https://notational.net). It has one window, one search field, and a folder of plain Markdown files. You type, and nv either finds the note or makes it. There are no folders to file into, no titles to fill in and no sync service, so the notes stay ordinary text files that any other app can read.

## How it works

- **Search or create.** Type to search every note. Titles match fuzzily, so `clm gear` finds "Climbing Gear", and text matches by word start. ↩ opens the selected note, or creates one titled with what you typed when nothing matches. ⌘↩ always creates.
- **Keyboard first.** ↑ ↓ move through results. Esc goes from the note back to the search field, and clears it there. ⌥Space shows or hides nv from anywhere.
- **Plain files.** The filename is the title. nv reads `.md` and `.txt` files in the folder and its subfolders, saves as you type, and picks up changes that other apps, scripts or sync make.
- **Markdown.** Headings, bold, italic, inline code, links, lists, quotes and tables are styled as you write. ⌘B, ⌘I and ⌘K wrap the selection, and ⌘-click opens a link. ↩ continues a list or quote and ends it on an empty item. ⇥ and ⇧⇥ nest a list item.
- **Tags.** Tags live in the file's frontmatter as `tags: [a, b]`. The editor hides the frontmatter. The note's tags sit under it, and you click there to edit them. `#tag` in the search field filters by tag, and so does the tag panel (the Tags button or ⌥⌘S). ⌘U lists the notes without tags (`#untagged`), such as files copied into the folder, and ⌘T jumps to the tag field.
- **Rename and trash.** ⌘R renames the note's file and its `# Title` line. ⇧⌘⌫ moves the note to the Trash.
- **Claude tagging (optional).** Note ▸ Tag Untagged Notes… (⇧⌘T) has Claude tag every note without tags, picking from the tags you already use. A note you edit gets tagged when you leave it. Notes tagged `private` are never sent.

## Install

nv is build-only. There is no download, so you build it on your own Mac as [Build](#build) describes. It needs macOS 15 Sequoia or later, on Apple Silicon or Intel. A copy you build yourself opens without a Gatekeeper warning.

## Setup

Notes live in `~/Documents/Notes`, which nv creates on first launch. To use another folder, quit nv and run:

```sh
defaults write local.nv folder ~/path/to/notes
```

Notes use OpenMono, which ships with nv. To use another installed monospaced font, give its PostScript name without the weight, then restart nv. nv looks for the `-Regular`, `-SemiBold` (or `-Semibold`) and `-Bold` faces and falls back to OpenMono if `-Regular` is missing:

```sh
defaults write local.nv font NordwandMono
```

`defaults delete local.nv font` goes back to OpenMono.

Tagging needs an Anthropic API key in the Keychain. This prompts for the key, so it never lands in your shell history:

```sh
security add-generic-password -U -s local.nv -a anthropic -w
```

macOS asks once whether nv may read it. Choose Always Allow. Without a key everything else works, and tagging reports that the key is missing. Tagging sends each note's title and text to Anthropic's API.

## Build

Requires Xcode or the Command Line Tools with Swift 6.

```sh
git clone https://github.com/pfinette/nv.git
cd nv
./install.sh              # builds a universal app and installs it
./install.sh --build-only # stops at .build/bundle.noindex/nv.app
swift test                # search, frontmatter, styling and rename tests
```

`install.sh` installs to `/Applications/Werkzeuge`. Set `APPS_DIR` to install somewhere else.

## Credits

nv owes its idea, its name and its single search field to Zachary Schneirov's [Notational Velocity](https://notational.net), and to Brett Terpstra's nvALT, which kept that idea going. It shares no code with either.

## License

MIT. No dependencies beyond Apple's frameworks. The bundled OpenMono font is under the SIL Open Font License 1.1 (`assets/fonts/OFL.txt`).
