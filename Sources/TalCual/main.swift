import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let dictation = Dictation()
    private var statusMenu: StatusMenuController?

    func applicationWillTerminate(_ notification: Notification) { statusMenu?.quitting() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // `--notes <folder>` opens the notes window on another folder, for checking it with sample notes
        // and a sample history.txt. `--history` opens it on History.
        let arguments = CommandLine.arguments
        let sample = arguments.firstIndex(of: "--notes").flatMap { arguments.dropFirst($0 + 1).first }
            .map { URL(fileURLWithPath: $0, isDirectory: true) }
        statusMenu = StatusMenuController(dictation: dictation, notesFolder: sample ?? Storage.notes,
                                          history: sample?.appendingPathComponent("history.txt") ?? Storage.history)
        if sample != nil { statusMenu?.showNotes() }
        if arguments.contains("--history") { statusMenu?.showHistory() }
        statusMenu?.start()
        // `open Tal Cual.app --args --settings 1` opens straight to a Settings tab, for checking the window.
        if let flag = CommandLine.arguments.firstIndex(of: "--settings") {
            let next = CommandLine.arguments.dropFirst(flag + 1).first
            statusMenu?.openSettings(tab: next.flatMap(Int.init) ?? 0)
        }
        // `--menu` opens the menu bar menu once the model is loaded, for screenshots.
        if CommandLine.arguments.contains("--menu") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.statusMenu?.openMenu() }
        }
        // `--new-note <audio file>` makes a note from a recording.
        if let clip = arguments.firstIndex(of: "--new-note").flatMap({ arguments.dropFirst($0 + 1).first }) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                try? self?.dictation.makeNote(from: URL(fileURLWithPath: clip))
            }
        }
        // `--listen` shows the listening panel for 6 seconds and pastes nothing.
        if CommandLine.arguments.contains("--listen") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.dictation.showListening(seconds: 6) }
        }
    }
}

// Before anything opens a file: this may bring them over from the app's old name.
Storage.prepare()
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
