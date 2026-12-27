import AppKit

/// The menu bar item. The icon shows the state at a glance; settings live in
/// the Settings window.
@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let dictation: Dictation
    private let settings: SettingsWindowController
    private let welcome: WelcomeWindowController
    private let panel: ListeningPanelController
    private let notes: NotesWindowController
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    init(dictation: Dictation, notesFolder: URL = Storage.notes, history: URL = Storage.history) {
        self.dictation = dictation
        panel = ListeningPanelController(dictation: dictation)
        notes = NotesWindowController(dictation: dictation, folder: notesFolder, history: history)
        welcome = WelcomeWindowController(dictation: dictation)
        settings = SettingsWindowController(dictation: dictation, notes: notes.store, history: notes.historySync, welcome: welcome)
        super.init()
        NSApp.mainMenu = MainMenu.make(target: self, newNote: #selector(newNote), settings: #selector(showSettings))
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        dictation.onChange = { [weak self] in
            self?.updateIcon()
            self?.panel.update()
            self?.notes.dictationChanged()
        }
        updateIcon()
    }

    private func updateIcon() {
        let symbol: String
        switch dictation.state {
        case .loading: symbol = "waveform.badge.ellipsis"
        case .ready: symbol = "waveform"
        // Not a mic: macOS already shows its own mic indicator while recording.
        case .listening: symbol = "waveform.circle.fill"
        case .transcribing: symbol = "ellipsis"
        case .problem: symbol = "exclamationmark.triangle"
        }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Tal Cual")
            ?? NSImage(systemSymbolName: "waveform", accessibilityDescription: "Tal Cual")
        image?.isTemplate = true
        item.button?.image = image
    }

    /// The first line of the menu, with the key drawn as its SF Symbol.
    private var statusLine: NSAttributedString {
        let key = dictation.key
        func withKey(_ before: String, _ after: String) -> NSAttributedString {
            let text = NSMutableAttributedString(string: before + key.prefix)
            if let image = NSImage(systemSymbolName: key.symbolName, accessibilityDescription: key.title) {
                let attachment = NSTextAttachment()
                attachment.image = image
                text.append(NSAttributedString(attachment: attachment))
            }
            text.append(NSAttributedString(string: after))
            text.addAttributes([.font: NSFont.menuFont(ofSize: 0), .foregroundColor: NSColor.secondaryLabelColor],
                               range: NSRange(location: 0, length: text.length))
            return text
        }
        func plain(_ message: String) -> NSAttributedString {
            NSAttributedString(string: message, attributes: [.font: NSFont.menuFont(ofSize: 0), .foregroundColor: NSColor.secondaryLabelColor])
        }
        switch dictation.state {
        case .loading: return plain("Loading…")
        case .ready: return withKey("Hold ", " to talk")
        case .listening(let handsFree, let galician):
            let language = galician ? " (Galician)" : ""
            return handsFree ? withKey("Press ", " to stop\(language)") : plain("Listening\(language)…")
        case .transcribing: return plain("Writing…")
        case .problem(let problem): return plain(problem.message)
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let status = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        status.attributedTitle = statusLine
        status.isEnabled = false
        menu.addItem(status)

        if case .problem(let problem) = dictation.state {
            switch problem {
            case .microphone:
                menu.addItem(action("Open Microphone Settings…", #selector(openPrivacy)))
            case .inputMonitoring:
                menu.addItem(action("Open Input Monitoring Settings…", #selector(openPrivacy)))
                // macOS often applies this one only after a relaunch.
                menu.addItem(action("Restart Tal Cual", #selector(restart)))
            case .accessibility:
                menu.addItem(action("Open Accessibility Settings…", #selector(openPrivacy)))
                menu.addItem(action("Restart Tal Cual", #selector(restart)))
            case .needsRestart:
                menu.addItem(action("Restart Tal Cual", #selector(restart)))
            case .noModel:
                menu.addItem(disabled("Run scripts/install-model.sh, then try again"))
                menu.addItem(action("Try Again", #selector(retry)))
            case .modelFailed, .microphoneFailed:
                menu.addItem(action("Try Again", #selector(retry)))
            }
        }

        menu.addItem(.separator())
        if dictation.handsFree {
            menu.addItem(action(dictation.makingNote ? "Finish Note" : "Finish", #selector(finish)))
            menu.addItem(action("Cancel", #selector(cancel)))
        } else if dictation.state == .ready {
            menu.addItem(action("New Note", #selector(newNote)))
        }
        menu.addItem(action("Notes", #selector(showNotes)))
        menu.addItem(action("History", #selector(showHistory)))
        menu.addItem(.separator())
        if dictation.lastText != nil {
            menu.addItem(action("Copy Last Dictation", #selector(copyLast)))
        }
        menu.addItem(action("How Tal Cual Works", #selector(showWelcome)))
        menu.addItem(action("Settings…", #selector(showSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Tal Cual", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        entry.isEnabled = false
        return entry
    }

    private func action(_ title: String, _ selector: Selector, key: String = "") -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        entry.target = self
        return entry
    }

    func quitting() { notes.store.saveNow() }

    @objc func newNote() {
        dictation.newNote()
    }

    @objc func showNotes() {
        notes.show(.notes)
    }

    @objc private func finish() {
        dictation.finish()
    }

    @objc private func cancel() {
        dictation.cancel()
    }

    @objc private func showWelcome() {
        welcome.show()
    }

    /// Opens the welcome window if it hasn't been seen. The permission questions wait until it's closed.
    func start() {
        let ready = Permissions.hasInputMonitoring && Permissions.hasAccessibility
        if ready || !WelcomeWindowController.isNeeded { dictation.start() }
        guard WelcomeWindowController.isNeeded else { return }
        welcome.show { [dictation] in if !ready { dictation.start() } }
    }

    @objc private func showSettings() {
        settings.show()
    }

    /// Opens the menu without a click, for screenshots.
    func openMenu() {
        item.button?.performClick(nil)
    }

    func openSettings(tab index: Int) {
        settings.show(tab: index)
    }

    @objc func showHistory() {
        notes.show(.history)
    }

    @objc private func copyLast() {
        if let last = dictation.lastText { Paster.copy(last) }
    }

    @objc private func openPrivacy() {
        if case .problem(let problem) = dictation.state { Permissions.openSettings(for: problem) }
    }

    @objc private func restart() {
        Permissions.relaunch()
    }

    @objc private func retry() {
        dictation.retry()
    }
}
