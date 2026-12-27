import AppKit
import SwiftUI

/// Says where your words go. Opens by itself the first time, before macOS asks for permissions, and from the
/// menu and Settings after that.
@MainActor
final class WelcomeWindowController: NSObject, NSWindowDelegate {
    private let dictation: Dictation
    private var window: NSWindow?
    private var closed: (() -> Void)?

    static var isNeeded: Bool { !UserDefaults.standard.bool(forKey: "welcomed") }

    init(dictation: Dictation) { self.dictation = dictation }

    func show(closed: (() -> Void)? = nil) {
        if let closed { self.closed = closed }
        // Made again each time, since the key and the permissions may have changed.
        let view = WelcomeView(key: dictation.key, asksPermissions: !Permissions.hasInputMonitoring || !Permissions.hasAccessibility) { [weak self] in
            self?.window?.close()
        }
        let host = NSHostingController(rootView: view)
        if let window {
            window.contentViewController = host
        } else {
            let window = NSWindow(contentViewController: host)
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.title = "Welcome to Tal Cual"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.delegate = self
            self.window = window
        }
        window?.center()
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }

    func windowWillClose(_ notification: Notification) {
        UserDefaults.standard.set(true, forKey: "welcomed")
        closed?()
        closed = nil
    }
}

private struct WelcomeView: View {
    let key: TriggerKey
    let asksPermissions: Bool
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 60, height: 60).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tal Cual").font(.title.bold())
                    Text("Writes down what you say, just as you said it.").foregroundStyle(.secondary)
                }
            }
            part("Write in any app", key.symbolName,
                 "Click where you want the text, hold \(key.title), talk, and let go. What you said is pasted there. **History** keeps a record of it, in case it lands in the wrong place.")
            part("Make a note", "square.and.pencil",
                 "Choose **New Note** in the menu bar and talk. Nothing is pasted. It’s saved in **Notes**, where you can edit it. Holding the key with the Tal Cual window in front does the same.")
            part("On iPhone and iPad", "iphone",
                 "Everything you say there becomes a note. To see your notes and this Mac’s history on all your devices, turn on iCloud in Settings.")
            if asksPermissions {
                Text("Next, macOS asks you to allow the microphone, noticing the key, and pasting. Tal Cual needs all three.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button(asksPermissions ? "Continue" : "Done", action: done).keyboardShortcut(.defaultAction).controlSize(.large)
            }
        }
        .padding(28)
        .frame(width: 480)
    }

    private func part(_ title: LocalizedStringKey, _ image: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: image).font(.title2).foregroundStyle(.tint).frame(width: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
