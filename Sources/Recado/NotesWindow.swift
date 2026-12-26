import AppKit
import Observation
import SwiftUI

/// The notes window. Recado has no Dock icon until it opens, and loses it again when it closes.
@MainActor
final class NotesWindowController: NSObject, NSWindowDelegate {
    @MainActor @Observable
    final class Model {
        var selected: Note.ID?
        var problem: String?
    }

    private let dictation: Dictation
    private let store: NoteStore
    private let model = Model()
    private var window: NSWindow?

    init(dictation: Dictation, folder: URL) {
        self.dictation = dictation
        store = NoteStore(folder: folder)
        super.init()
        dictation.onNote = { [weak self] in self?.add($0) }
        // With this window in front and no cursor in a note, there's nowhere to paste: make a note instead.
        dictation.wantsNote = { [weak self] in
            guard let window = self?.window, window.isKeyWindow else { return false }
            return !(window.firstResponder is NSTextView)
        }
    }

    func show() {
        store.reload()
        if window == nil {
            let host = NSHostingController(rootView: NotesView(store: store, dictation: dictation, model: model))
            host.sceneBridgingOptions = [.toolbars, .title]
            let window = NSWindow(contentViewController: host)
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.title = "Recado"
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
        show()
    }

    // Files may have changed while another app was in front.
    func windowDidBecomeKey(_ notification: Notification) { store.reload() }

    func windowWillClose(_ notification: Notification) { NSApp.setActivationPolicy(.accessory) }
}

private struct NotesView: View {
    let store: NoteStore
    let dictation: Dictation
    @Bindable var model: NotesWindowController.Model
    @State private var search = ""

    private var days: [(day: Date, notes: [Note])] { store.days(matching: search) }

    private var note: Note? { store.notes.first { $0.id == model.selected } }

    var body: some View {
        NavigationSplitView {
            List(selection: $model.selected) {
                ForEach(days, id: \.day) { group in
                    Section(group.day.dayName) {
                        ForEach(group.notes) { note in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(note.text).lineLimit(3)
                                Text(note.date, format: .dateTime.hour().minute()).font(.subheadline).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                            .contextMenu {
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
                if store.notes.isEmpty {
                    ContentUnavailableView("No Notes", systemImage: "waveform", description: Text("Choose New Note and talk."))
                } else if days.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .searchable(text: $search, placement: .sidebar)
            .navigationSplitViewColumnWidth(min: 220, ideal: 270, max: 380)
        } detail: {
            Group {
                if let note {
                    NoteEditor(note: note, store: store, model: model).id(note.id)
                        .navigationTitle(note.date.dayName)
                        .navigationSubtitle(note.date.formatted(.dateTime.hour().minute()))
                } else {
                    ContentUnavailableView("No Note Selected", systemImage: "waveform")
                        .navigationTitle("Recado")
                        .navigationSubtitle("")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toolbar {
                ToolbarItemGroup {
                    if let note {
                        Button("Copy", systemImage: "doc.on.doc") { Paster.copy(note.text) }.help("Copy the note")
                        ShareLink(item: note.text).help("Share the note")
                        Button("Move to Trash", systemImage: "trash") { delete(note) }.help("Move the note to the Trash")
                    }
                }
                ToolbarItem(placement: .primaryAction) { talkButton }
            }
        }
        .alert("Something Went Wrong", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
        } message: {
            Text(model.problem ?? "")
        }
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
