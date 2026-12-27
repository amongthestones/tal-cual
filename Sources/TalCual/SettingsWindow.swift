import AppKit
import ServiceManagement
import SwiftUI

/// The Settings window: an AppKit tab view in toolbar style (the standard
/// macOS settings look) with a SwiftUI form in each tab.
@MainActor
final class SettingsWindowController {
    private let dictation: Dictation
    private let replacements = ReplacementsStore()
    private let galicianDownload = GalicianDownload()
    private let notes: NoteStore
    private let history: HistorySync
    private let welcome: WelcomeWindowController
    private var window: NSWindow?

    init(dictation: Dictation, notes: NoteStore, history: HistorySync, welcome: WelcomeWindowController) {
        self.dictation = dictation
        self.notes = notes
        self.history = history
        self.welcome = welcome
        galicianDownload.onInstalled = { [dictation] in
            Task { await dictation.loadGalician() }
        }
    }

    func show(tab index: Int? = nil) {
        // The file may have been edited by hand since the window last opened.
        replacements.reload()
        if window == nil {
            let tabs = NSTabViewController()
            tabs.tabStyle = .toolbar
            tabs.addTabViewItem(tab("General", symbol: "gearshape", GeneralSettings(dictation: dictation, download: galicianDownload, notes: notes, history: history, showWelcome: { [welcome] in welcome.show() }).frame(width: 520, height: 660)))
            tabs.addTabViewItem(tab("Replacements", symbol: "character.cursor.ibeam", ReplacementsSettings(store: replacements).frame(width: 520, height: 420)))
            let window = NSWindow(contentViewController: tabs)
            window.styleMask = [.titled, .closable]
            window.toolbarStyle = .preference
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        if let index, let tabs = window?.contentViewController as? NSTabViewController {
            tabs.selectedTabViewItemIndex = index
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func tab(_ label: String, symbol: String, _ view: some View) -> NSTabViewItem {
        let controller = NSHostingController(rootView: view)
        // Each tab sizes the window to fit, and its title becomes the window title.
        controller.sizingOptions = .preferredContentSize
        controller.title = label
        let item = NSTabViewItem(viewController: controller)
        item.label = label
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        return item
    }
}

// MARK: - General

struct GeneralSettings: View {
    @Bindable var dictation: Dictation
    let download: GalicianDownload
    let notes: NoteStore
    let history: HistorySync
    let showWelcome: () -> Void
    @AppStorage("syncNotes") private var syncNotes = false
    @AppStorage("syncHistory") private var syncHistory = false
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section {
                Picker("Dictation key", selection: $dictation.key) {
                    ForEach(TriggerKey.allCases, id: \.self) { key in
                        Label(key.title, systemImage: key.symbolName).tag(key)
                    }
                }
            } footer: {
                Text("Hold the key to talk and let go to paste. Double-press for hands-free, then press again to stop. A quick tap still does whatever macOS does with the key.")
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("Galician") { galicianStatus }
            } footer: {
                Text("\(galicianHint) with the key for Galician. Its model is a separate \(GalicianModel.sizeText) download. Apart from iCloud, if you turn it on, that’s the only time Tal Cual goes online.")
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("Where your words go") { Button("How It Works", action: showWelcome) }
            } footer: {
                Text("With another app in front, they’re pasted there and recorded in History. With New Note, or Tal Cual’s own window in front, they’re saved in Notes.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Remove “uh” and “um”", isOn: $dictation.removeFillers)
            } footer: {
                Text("Takes out uh, um, erm, hmm and ehm, and eh or hum between commas (“¿eh?” stays). Nothing else in what you said is changed.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Show a panel while listening", isOn: $dictation.showPanel)
            } footer: {
                Text("Shows your voice level at the bottom of the screen, and says so when the microphone sends no sound.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Sync notes with iCloud", isOn: $syncNotes)
                    .onChange(of: syncNotes) { _, on in
                        if on { return _ = Task { await notes.startSync() } }
                        do { try notes.stopSync() } catch { notes.problem = error.localizedDescription }
                    }
                if syncNotes, notes.sync == .unavailable {
                    Label("iCloud Drive isn’t available, so notes stay on this Mac for now.", systemImage: "exclamationmark.triangle")
                }
            } footer: {
                Text("Keeps your notes in a Tal Cual folder in iCloud Drive, the same on your Mac, iPhone and iPad.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Show history on iPhone and iPad", isOn: $syncHistory)
                    .onChange(of: syncHistory) { history.update(after: .zero) }
                if syncHistory, history.unavailable {
                    Label("iCloud Drive isn’t available, so history stays on this Mac for now.", systemImage: "exclamationmark.triangle")
                }
            } footer: {
                Text("Keeps a copy of everything you’ve dictated on this Mac in iCloud Drive, to read in Tal Cual on your other devices. Turning it off removes the copy.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Open at login", isOn: $openAtLogin)
                    .onChange(of: openAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            Storage.appendToLog("open at login: \(error)")
                        }
                        openAtLogin = SMAppService.mainApp.status == .enabled
                    }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private var galicianStatus: some View {
        if dictation.galicianReady {
            HStack {
                Text("Installed").foregroundStyle(.secondary)
                Button("Remove") { Task { await dictation.removeGalician() } }
            }
        } else if dictation.galicianLoading {
            HStack {
                ProgressView().controlSize(.small)
                Text("Loading…").foregroundStyle(.secondary)
            }
        } else {
            switch download.phase {
            case .idle:
                Button("Download (\(GalicianModel.sizeText))") { download.start() }
            case .downloading(let fraction):
                HStack {
                    ProgressView(value: fraction).frame(width: 140)
                    Button("Cancel") { download.cancel() }
                }
            case .installing:
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Checking and installing…").foregroundStyle(.secondary)
                }
            case .failed(let message):
                VStack(alignment: .trailing) {
                    Button("Try Again") { download.start() }
                    Text(message).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var galicianHint: String {
        dictation.key == .rightOption ? "Hold Control" : "Hold Option or Control"
    }
}

// MARK: - Replacements

/// The rows of replacements.txt, saved back to the file on every edit.
@MainActor
@Observable
final class ReplacementsStore {
    struct Row: Identifiable, Equatable {
        let id = UUID()
        var heard: String
        var written: String
    }

    var rows: [Row] = [] {
        didSet { Storage.saveReplacements(rows.map { .init(heard: $0.heard, written: $0.written) }) }
    }

    func reload() {
        let loaded = Storage.loadReplacements().map { Row(heard: $0.heard, written: $0.written) }
        // Keep the rows (and their ids) when nothing changed on disk, so the
        // table doesn't lose its selection, and skip the save that would follow.
        if loaded.map(\.heard) != rows.map(\.heard) || loaded.map(\.written) != rows.map(\.written) {
            rows = loaded
        }
    }

    func binding(for id: Row.ID, _ field: WritableKeyPath<Row, String>) -> Binding<String> {
        Binding(
            get: { self.rows.first { $0.id == id }?[keyPath: field] ?? "" },
            set: { value in
                guard let index = self.rows.firstIndex(where: { $0.id == id }) else { return }
                self.rows[index][keyPath: field] = value
            }
        )
    }
}

struct ReplacementsSettings: View {
    let store: ReplacementsStore
    @State private var selection = Set<ReplacementsStore.Row.ID>()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("For names and words Tal Cual gets wrong. Whole words only; capitals on the left don't matter. Changes apply to the next dictation.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 0) {
                Table(store.rows, selection: $selection) {
                    TableColumn("Tal Cual writes") { row in
                        TextField("Tal Cual writes", text: store.binding(for: row.id, \.heard))
                            .labelsHidden()
                    }
                    TableColumn("You want") { row in
                        TextField("You want", text: store.binding(for: row.id, \.written))
                            .labelsHidden()
                    }
                }
                Divider()
                HStack(spacing: 0) {
                    Button {
                        let row = ReplacementsStore.Row(heard: "", written: "")
                        store.rows.append(row)
                        selection = [row.id]
                    } label: {
                        Image(systemName: "plus").frame(width: 24, height: 20)
                    }
                    .help("Add a replacement")
                    Divider().frame(height: 16)
                    Button {
                        store.rows.removeAll { selection.contains($0.id) }
                        selection = []
                    } label: {
                        Image(systemName: "minus").frame(width: 24, height: 20)
                    }
                    .disabled(selection.isEmpty)
                    .help("Remove the selected replacements")
                    Spacer()
                    Button("Show File") {
                        NSWorkspace.shared.activateFileViewerSelecting([Storage.replacements])
                    }
                    .padding(.trailing, 6)
                }
                .buttonStyle(.borderless)
                .padding(4)
            }
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(.separator))
        }
        .padding(20)
    }
}
