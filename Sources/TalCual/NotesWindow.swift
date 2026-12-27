import AppKit
import Observation
import SwiftUI

/// The window with notes and history. Tal Cual has no Dock icon until it opens, and loses it again when it closes.
@MainActor
final class NotesWindowController: NSObject, NSWindowDelegate {
    @MainActor @Observable
    final class Model {
        var section = Section.notes
        var selected: Note.ID?
        var selectedEntry: HistoryEntry.ID?
        var problem: String?
    }

    enum Section { case notes, history }

    private let dictation: Dictation
    let store: NoteStore
    private let history: HistoryStore
    let historySync: HistorySync
    private let model = Model()
    private var window: NSWindow?
    private var syncs = false

    init(dictation: Dictation, folder: URL, history: URL) {
        self.dictation = dictation
        store = NoteStore(folder: folder)
        self.history = HistoryStore(file: history)
        historySync = HistorySync(file: history)
        super.init()
        store.log = Storage.appendToLog
        // Not for `--notes`, which looks at a sample folder, unless `--sync` asks to try sync with it.
        syncs = folder == Storage.notes || CommandLine.arguments.contains("--sync")
        if syncs {
            if UserDefaults.standard.bool(forKey: "syncNotes") { Task { await store.startSync() } }
            historySync.update()
        }
        dictation.onNote = { [weak self] in self?.add($0) }
        // With this window in front and no cursor in a note, there's nowhere to paste: make a note instead.
        dictation.wantsNote = { [weak self] in
            guard let window = self?.window, window.isKeyWindow else { return false }
            return (window.firstResponder as? NSTextView)?.isEditable != true
        }
    }

    func show(_ section: Section) {
        model.section = section
        reload()
        if section == .history, model.selectedEntry == nil { model.selectedEntry = history.entries.first?.id }
        if window == nil {
            let host = NSHostingController(rootView: NotesView(store: store, history: history, historyChanged: { [weak self] in self?.dictationChanged() }, dictation: dictation, model: model))
            host.sceneBridgingOptions = [.toolbars, .title]
            let window = NSWindow(contentViewController: host)
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.title = "Tal Cual"
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.setContentSize(NSSize(width: 860, height: 560))
            window.contentMinSize = NSSize(width: 600, height: 360)
            window.center()
            window.setFrameAutosaveName("Notes")
            self.window = window
        }
        NSApp.setActivationPolicy(.regular)
        window?.orderFrontRegardless()
        // On the next turn: macOS ignores activation until the Dock icon is in place.
        DispatchQueue.main.async { [window] in
            NSApp.activate()
            window?.makeKeyAndOrderFront(nil)
        }
    }

    private func add(_ text: String) {
        store.reload()
        do {
            model.selected = try store.add(text).id
        } catch {
            // Never lose what was said.
            Storage.appendToHistory(text)
            Storage.appendToLog("note not saved: \(error)")
            model.problem = "The note couldn’t be saved, so its text is in History. \(error.localizedDescription)"
        }
        show(.notes)
    }

    /// A dictation pasted into another app shows up here if the window is open beside it.
    func dictationChanged() {
        guard dictation.state == .ready else { return }
        if window?.isVisible == true { history.reload() }
        if syncs { historySync.update() }
    }

    private func reload() {
        store.reload()
        // iCloud may have been turned on since.
        if store.sync == .unavailable { Task { await store.startSync() } }
        history.reload()
    }

    // Files may have changed while another app was in front.
    func windowDidBecomeKey(_ notification: Notification) { reload() }

    func windowDidResignKey(_ notification: Notification) { store.saveNow() }

    func windowWillClose(_ notification: Notification) {
        store.saveNow()
        NSApp.setActivationPolicy(.accessory)
    }
}

private struct NotesView: View {
    let store: NoteStore
    let history: HistoryStore
    let historyChanged: () -> Void
    let dictation: Dictation
    @Bindable var model: NotesWindowController.Model
    @State private var search = ""
    @State private var deleting: HistoryEntry?

    private var note: Note? { store.notes.first { $0.id == model.selected } }

    private var entry: HistoryEntry? { history.entries.first { $0.id == model.selectedEntry } }

    var body: some View {
        NavigationSplitView {
            Group {
                switch model.section {
                case .notes: notesList
                case .history: historyList
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 5) {
                    Picker("Show", selection: $model.section) {
                        Text("Notes").tag(NotesWindowController.Section.notes)
                        Text("History").tag(NotesWindowController.Section.history)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    Text(model.section == .notes ? "Saved here, not pasted" : "Pasted into other apps")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }
            .searchable(text: $search, placement: .sidebar)
            .navigationSplitViewColumnWidth(min: 220, ideal: 270, max: 380)
        } detail: {
            Group {
                switch model.section {
                case .notes: noteDetail
                case .history: entryDetail
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toolbar {
                ToolbarItemGroup {
                    if model.section == .notes, let note {
                        copyAndShare(note.text)
                        Button("Move to Trash", systemImage: "trash") { delete(note) }.help("Move the note to the Trash")
                    } else if model.section == .history, let entry {
                        Button("Save as Note", systemImage: "note.text.badge.plus") { saveAsNote(entry) }.help("Save a copy in Notes")
                        copyAndShare(entry.text)
                        Button("Delete", systemImage: "trash") { deleting = entry }.help("Delete from History")
                    }
                }
                ToolbarItem(placement: .primaryAction) { talkButton }
            }
        }
        .alert("Delete This Dictation?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { entry in
            Button("Delete", role: .destructive) { delete(entry) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("It will be removed from History. You can’t undo this.")
        }
        .alert("Something Went Wrong", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
        } message: {
            Text(model.problem ?? "")
        }
        .onChange(of: store.problem) {
            guard let problem = store.problem else { return }
            model.problem = problem
            store.problem = nil
        }
    }

    private var notesList: some View {
        let days = store.days(matching: search)
        return List(selection: $model.selected) {
            ForEach(days, id: \.day) { group in
                Section(group.day.dayName) {
                    ForEach(group.notes) { note in
                        row(note.text, note.date).contextMenu {
                            Button("Copy") { Paster.copy(note.text) }
                            Button("Show in Finder") { reveal(note) }
                            Divider()
                            Button("Move to Trash") { delete(note) }
                        }
                    }
                }
            }
        }
        .onDeleteCommand { if let note { delete(note) } }
        .overlay {
            if store.notes.isEmpty, store.sync == .starting {
                ProgressView("Opening iCloud…")
            } else if store.notes.isEmpty {
                ContentUnavailableView("No Notes", systemImage: "waveform", description: Text("Choose New Note and talk."))
            } else if days.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
    }

    private var historyList: some View {
        let days = history.entries.days(matching: search)
        return List(selection: $model.selectedEntry) {
            ForEach(days, id: \.day) { group in
                Section(group.day.dayName) {
                    ForEach(group.entries) { entry in
                        row(entry.text, entry.date).contextMenu {
                            Button("Save as Note") { saveAsNote(entry) }
                            Button("Copy") { Paster.copy(entry.text) }
                            Divider()
                            Button("Delete…") { deleting = entry }
                        }
                    }
                }
            }
        }
        .onDeleteCommand { deleting = entry }
        .overlay {
            if history.entries.isEmpty {
                ContentUnavailableView("No History", systemImage: "clock", description: Text("What you dictate in other apps is kept here."))
            } else if days.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
    }

    private func row(_ text: String, _ date: Date) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(text).lineLimit(3)
            Text(date, format: .dateTime.hour().minute()).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var noteDetail: some View {
        if let note {
            NoteEditor(note: note, store: store, model: model).id(note.id)
                .navigationTitle(note.date.dayName)
                .navigationSubtitle(note.date.formatted(.dateTime.hour().minute()))
        } else {
            nothingSelected("No Note Selected", "waveform")
        }
    }

    @ViewBuilder private var entryDetail: some View {
        if let entry {
            ScrollView {
                Text(entry.text)
                    .font(.title3)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Lines up with the text of a note, which TextEditor insets by 5.
                    .padding(.horizontal, 19)
                    .padding(.vertical, 12)
            }
            .id(entry.id)
            .navigationTitle(entry.date.dayName)
            .navigationSubtitle(entry.date.formatted(.dateTime.hour().minute()))
        } else {
            nothingSelected("No Dictation Selected", "clock")
        }
    }

    private func nothingSelected(_ title: LocalizedStringKey, _ image: String) -> some View {
        ContentUnavailableView(title, systemImage: image)
            .navigationTitle("Tal Cual")
            .navigationSubtitle("")
    }

    @ViewBuilder private func copyAndShare(_ text: String) -> some View {
        Button("Copy", systemImage: "doc.on.doc") { Paster.copy(text) }.help("Copy the text")
        ShareLink(item: text).help("Share the text")
    }

    @ViewBuilder private var talkButton: some View {
        if dictation.handsFree {
            Button("Finish", systemImage: "stop.fill") { dictation.finish() }
                .labelStyle(.titleAndIcon)
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .help("Stop listening and write it down. Esc cancels.")
        } else {
            Button("New Note", systemImage: "mic.fill") { dictation.newNote() }
                .labelStyle(.titleAndIcon)
                .disabled(dictation.state != .ready)
                .help("Talk to make a note")
        }
    }

    private func reveal(_ note: Note) {
        NSWorkspace.shared.activateFileViewerSelecting([store.file(for: note)])
    }

    private func delete(_ note: Note) {
        if model.selected == note.id { model.selected = nil }
        do { try store.delete(note) } catch { model.problem = error.localizedDescription }
    }

    /// The dictation stays in History too.
    private func saveAsNote(_ entry: HistoryEntry) {
        do {
            model.selected = try store.add(entry.text).id
            search = ""
            model.section = .notes
        } catch { model.problem = error.localizedDescription }
    }

    private func delete(_ entry: HistoryEntry) {
        // Entries are known by their place in the file, which changes when one goes.
        model.selectedEntry = nil
        do { try history.delete(entry) } catch { model.problem = error.localizedDescription }
        historyChanged()
    }
}

private struct NoteEditor: View {
    let note: Note
    let store: NoteStore
    let model: NotesWindowController.Model
    @State private var text: String

    init(note: Note, store: NoteStore, model: NotesWindowController.Model) {
        self.note = note
        self.store = store
        self.model = model
        _text = State(initialValue: note.text)
    }

    var body: some View {
        TextEditor(text: $text)
            .font(.title3)
            .lineSpacing(3)
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .onChange(of: text) {
                guard text != note.text else { return }
                do { try store.update(note, text: text) } catch { model.problem = error.localizedDescription }
            }
            // The file was changed somewhere else.
            .onChange(of: note.text) { if note.text != text { text = note.text } }
    }
}
