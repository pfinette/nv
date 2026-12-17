import AppKit
import Carbon.HIToolbox
import SwiftUI

// nv: notes in the spirit of Notational Velocity. Type to search every note, ↩ to open the top
// match or create a note with that title. ⌥Space brings nv up from anywhere.

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var window: NSWindow!
    private var hotKey: EventHotKeyRef?
    private var settings: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // NV_APPEARANCE=dark|light pins the appearance, for screenshots.
        switch ProcessInfo.processInfo.environment["NV_APPEARANCE"] {
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        default: break
        }
        installMenu()
        Store.shared.start()

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1100, height: 700),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.title = "nv"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.backgroundColor = Theme.body
        window.contentMinSize = NSSize(width: 760, height: 420)
        window.isReleasedWhenClosed = false
        window.collectionBehavior = .moveToActiveSpace
        let host = NSHostingView(rootView: RootView())
        host.sizingOptions = []
        window.contentView = host
        window.center()
        window.setFrameAutosaveName("nv")
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()

        installHotKey()
    }

    /// Closing the window keeps nv running, so ⌥Space still works.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        summon()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        Store.shared.saveAll()
    }

    func applicationDidResignActive(_ notification: Notification) {
        Store.shared.saveAll()
    }

    // MARK: Hotkey

    /// Registers ⌥Space. Carbon hot keys need no accessibility permission.
    private func installHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            Task { @MainActor in (NSApp.delegate as? AppDelegate)?.toggle() }
            return noErr
        }, 1, &spec, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x4E56_4E56), id: 1)
        let status = RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey), id, GetApplicationEventTarget(), 0, &hotKey)
        if status != noErr { Store.shared.status = "⌥Space is taken by another app" }
    }

    /// ⌥Space hides nv when it's in front, and otherwise brings it up with the search field ready.
    private func toggle() {
        if NSApp.isActive, window.isKeyWindow { NSApp.hide(nil) } else { summon() }
    }

    private func summon() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        Store.shared.focusSearch += 1
    }

    // MARK: Menu

    @objc private func newNote(_ sender: Any?) {
        summon()
        Store.shared.newNote()
    }

    @objc private func search(_ sender: Any?) {
        summon()
    }

    @objc private func rename(_ sender: Any?) {
        guard let note = Store.shared.current else { return }
        let alert = NSAlert()
        alert.messageText = "Rename Note"
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        let field = NSTextField(string: note.title)
        field.frame = NSRect(x: 0, y: 0, width: 320, height: 24)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Store.shared.rename(note.url, to: field.stringValue)
    }

    @objc private func showSettings(_ sender: Any?) {
        if settings == nil {
            let host = NSHostingView(rootView: SettingsView())
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "Settings"
            w.backgroundColor = Theme.body
            w.isReleasedWhenClosed = false
            w.contentView = host
            w.center()
            settings = w
        }
        settings?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    @objc private func trash(_ sender: Any?) {
        Store.shared.trashSelected()
    }

    @objc private func toggleTags(_ sender: Any?) {
        Store.shared.showTags.toggle()
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(toggleTags(_:)) { item.title = Store.shared.showTags ? "Hide Tags" : "Show Tags" }
        return true
    }

    @objc private func editTags(_ sender: Any?) {
        guard Store.shared.current != nil else { return }
        Store.shared.focusTags += 1
    }

    @objc private func showUntagged(_ sender: Any?) {
        summon()
        Store.shared.showUntagged()
    }

    @objc private func tagAll(_ sender: Any?) {
        Task { await Tagger.tagAll() }
    }

    private func installMenu() {
        let main = NSMenu()

        let app = NSMenu()
        app.addItem(item("Settings…", #selector(showSettings(_:)), ","))
        app.addItem(.separator())
        app.addItem(withTitle: "Hide nv", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(.separator())
        app.addItem(withTitle: "Quit nv", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(withTitle: "nv", action: nil, keyEquivalent: "").submenu = app

        let note = NSMenu(title: "Note")
        note.addItem(item("New Note from Search", #selector(newNote(_:)), "\r"))
        note.addItem(item("Search", #selector(search(_:)), "l"))
        note.addItem(item("Rename…", #selector(rename(_:)), "r"))
        note.addItem(.separator())
        note.addItem(item("Edit Tags", #selector(editTags(_:)), "t"))
        note.addItem(item("Tag Untagged Notes…", #selector(tagAll(_:)), "t", [.command, .shift]))
        note.addItem(.separator())
        note.addItem(item("Move to Trash", #selector(trash(_:)), "\u{8}", [.command, .shift]))
        note.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        main.addItem(withTitle: "Note", action: nil, keyEquivalent: "").submenu = note

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Find…", action: #selector(NSTextView.performFindPanelAction(_:)), keyEquivalent: "f").tag = Int(NSFindPanelAction.showFindPanel.rawValue)
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit

        let format = NSMenu(title: "Format")
        format.addItem(withTitle: "Bold", action: #selector(TextView.toggleBold(_:)), keyEquivalent: "b")
        format.addItem(withTitle: "Italic", action: #selector(TextView.toggleItalic(_:)), keyEquivalent: "i")
        format.addItem(withTitle: "Link", action: #selector(TextView.insertMarkdownLink(_:)), keyEquivalent: "k")
        main.addItem(withTitle: "Format", action: nil, keyEquivalent: "").submenu = format

        let view = NSMenu(title: "View")
        view.addItem(item("Show Tags", #selector(toggleTags(_:)), "s", [.command, .option]))
        view.addItem(item("Untagged Notes", #selector(showUntagged(_:)), "u"))
        main.addItem(withTitle: "View", action: nil, keyEquivalent: "").submenu = view

        let windows = NSMenu(title: "Window")
        windows.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        main.addItem(withTitle: "Window", action: nil, keyEquivalent: "").submenu = windows
        NSApp.windowsMenu = windows

        NSApp.mainMenu = main
    }

    private func item(_ title: String, _ action: Selector, _ key: String, _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.keyEquivalentModifierMask = mods
        i.target = self
        return i
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
