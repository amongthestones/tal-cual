import AVFoundation
import SwiftUI

@main struct TalCualApp: App {
    @State private var store: NoteStore
    @State private var dictation: Dictation
    @State private var history = MacHistory()
    @Environment(\.scenePhase) private var phase
    @AppStorage("syncNotes") private var syncNotes = false
    @State private var permission = AVAudioApplication.shared.recordPermission

    init() {
        let store = NoteStore()
        _store = State(initialValue: store)
        _dictation = State(initialValue: Dictation(store: store))
    }

    var body: some Scene {
        WindowGroup {
            if permission == .granted {
                NotesView().environment(store).environment(dictation).environment(history)
            } else {
                AllowRecordingView(permission: $permission)
            }
        }
            .onChange(of: phase, initial: true) {
                if phase == .active {
                    store.reload()
                    history.log = store.log
                    history.reload()
                    if syncNotes { Task { await store.startSync() } }
                } else {
                    store.saveNow()
                }
                if phase == .active {
                    permission = AVAudioApplication.shared.recordPermission
                    dictation.appIsOpen(true)
                }
                if phase == .background { dictation.appIsOpen(false) }
            }
    }
}

/// Comes before everything else until the microphone is allowed, and again if it's turned off in Settings.
struct AllowRecordingView: View {
    @Binding var permission: AVAudioApplication.recordPermission
    @Environment(\.openURL) private var openURL

    var body: some View {
        ContentUnavailableView {
            Label("Allow Recording", systemImage: "mic.fill")
        } description: {
            Text(permission == .denied
                ? "The microphone is turned off for Tal Cual. Turn it on in Settings to start talking."
                : "Tal Cual only listens while you hold the button. It writes down what you say on this device and doesn’t keep the recording.")
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                if permission == .denied {
                    openURL(URL(string: UIApplication.openSettingsURLString)!)
                } else {
                    Task {
                        _ = await AVAudioApplication.requestRecordPermission()
                        permission = AVAudioApplication.shared.recordPermission
                    }
                }
            } label: {
                Text(permission == .denied ? "Open Settings" : "Continue").font(.headline).frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .frame(maxWidth: 420)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }
}

struct NotesView: View {
    @Environment(NoteStore.self) private var store
    @Environment(Dictation.self) private var dictation
    @Environment(\.horizontalSizeClass) private var width
    @Environment(MacHistory.self) private var history
    private enum Shown { case notes, history }
    @State private var section = Shown.notes
    @State private var selected: Note.ID?
    @State private var selectedEntry: HistoryEntry.ID?
    @State private var settings = false
    @State private var search = ""

    var body: some View {
        @Bindable var dictation = dictation
        NavigationSplitView {
            Group {
                if showsHistory { historyList } else { notesList }
            }
            .navigationTitle("Tal Cual")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
            .toolbar {
                // Only once a Mac shares its history.
                if !history.entries.isEmpty {
                    ToolbarItem(placement: .principal) {
                        Picker("Show", selection: $section) {
                            Text("Notes").tag(Shown.notes)
                            Text("History").tag(Shown.history)
                        }
                        .pickerStyle(.segmented)
                        .fixedSize()
                    }
                }
                ToolbarItem(placement: .primaryAction) { Button("Settings", systemImage: "gearshape") { settings = true } }
            }
            .safeAreaInset(edge: .bottom) { if width == .compact { TalkButton { _ in section = .notes } } }
        } detail: {
            Group {
                if showsHistory {
                    if let entry = history.entries.first(where: { $0.id == selectedEntry }) {
                        HistoryDetail(entry: entry) { saveAsNote(entry) }.id(entry.id)
                    } else {
                        ContentUnavailableView("No Dictation Selected", systemImage: "clock").frame(maxHeight: .infinity)
                    }
                } else if let note = store.notes.first(where: { $0.id == selected }) {
                    NoteView(note: note) { delete(note) }.id(note.id)
                } else {
                    ContentUnavailableView("No Note Selected", systemImage: "waveform")
                        .frame(maxHeight: .infinity)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if width == .regular {
                    TalkButton {
                        section = .notes
                        selected = $0.id
                    }
                }
            }
        }
        .sheet(isPresented: $settings) { SettingsView() }
        .alert("Something Went Wrong", isPresented: Binding(get: { dictation.problem != nil }, set: { if !$0 { dictation.problem = nil } })) {
        } message: {
            Text(dictation.problem ?? "")
        }
        .onChange(of: store.problem) {
            guard let problem = store.problem else { return }
            dictation.problem = problem
            store.problem = nil
        }
    }

    /// The dictation stays in History too.
    private func saveAsNote(_ entry: HistoryEntry) {
        do {
            selected = try store.add(entry.text).id
            search = ""
            section = .notes
        } catch { dictation.problem = error.localizedDescription }
    }

    private var showsHistory: Bool { section == .history && !history.entries.isEmpty }

    private var notesList: some View {
        let days = store.days(matching: search)
        return List(selection: $selected) {
            ForEach(days, id: \.day) { group in
                Section(group.day.dayName) { ForEach(group.notes) { row($0) } }
            }
        }
        .overlay {
            if store.notes.isEmpty, store.sync == .starting {
                ProgressView("Opening iCloud…")
            } else if store.notes.isEmpty {
                ContentUnavailableView("No Notes", systemImage: "waveform", description: Text("Hold the button and talk."))
            } else if days.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
    }

    private var historyList: some View {
        let days = history.entries.days(matching: search)
        return List(selection: $selectedEntry) {
            Text("Dictated on your Mac and pasted into other apps there.")
                .font(.footnote).foregroundStyle(.secondary)
                .listRowBackground(Color.clear).listRowInsets(.vertical, 0)
            ForEach(days, id: \.day) { group in
                Section(group.day.dayName) {
                    ForEach(group.entries) { entry in
                        NavigationLink(value: entry.id) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.text).lineLimit(3)
                                Text(entry.date, format: .dateTime.hour().minute()).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions {
                            Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = entry.text }
                        }
                    }
                }
            }
        }
        .overlay { if days.isEmpty { ContentUnavailableView.search(text: search) } }
    }

    private func row(_ note: Note) -> some View {
        NavigationLink(value: note.id) {
            VStack(alignment: .leading, spacing: 4) {
                Text(note.text).lineLimit(3)
                HStack {
                    Text(note.date, format: .dateTime.hour().minute())
                    if dictation.copied == note.id { Text("\(Image(systemName: "checkmark")) Copied") }
                }
                .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) { delete(note) }
            Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = note.text }
        }
    }

    private func delete(_ note: Note) {
        if selected == note.id { selected = nil }
        do { try store.delete(note) } catch { dictation.problem = error.localizedDescription }
    }
}

struct NoteView: View {
    @Environment(NoteStore.self) private var store
    @Environment(Dictation.self) private var dictation
    let note: Note
    let delete: () -> Void
    @State private var text: String

    init(note: Note, delete: @escaping () -> Void) {
        self.note = note
        self.delete = delete
        _text = State(initialValue: note.text)
    }

    var body: some View {
        TextEditor(text: $text)
            .font(.title3)
            .padding(.horizontal, 12)
            .onChange(of: text) {
                do { try store.update(note, text: text) } catch { dictation.problem = error.localizedDescription }
            }
            // It was changed on another device.
            .onChange(of: note.text) { if note.text != text { text = note.text } }
            .navigationTitle("\(note.date.dayName), \(note.date.formatted(.dateTime.hour().minute()))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = text }
                    ShareLink(item: text)
                }
                ToolbarSpacer(.fixed, placement: .primaryAction)
                ToolbarItem(placement: .primaryAction) { Button("Delete", systemImage: "trash", action: delete) }
            }
    }
}

/// Hold it and let go, or tap to start and tap again to stop. It never moves or changes under your finger;
/// it only turns red. Time and sound levels show above it.
struct TalkButton: View {
    @Environment(Dictation.self) private var dictation
    let done: (Note) -> Void
    @State private var touching = false
    // Resets when the system takes the touch away, which onEnded doesn't report. Too slow to notice a quick tap.
    @GestureState private var pressing = false
    /// When the press that started this dictation began.
    @State private var pressed: Date?

    private var live: Bool { dictation.state == .listening }
    private var handsFree: Bool { live && dictation.handsFree }
    private var waiting: Bool { dictation.state == .transcribing && !dictation.modelReady }

    var body: some View {
        Label(handsFree ? "Tap to Stop" : "Tap or Hold to Talk", systemImage: handsFree ? "stop.fill" : "mic.fill")
            .font(.title3.weight(.semibold))
            .foregroundStyle(live ? .white : .primary)
            .frame(maxWidth: 420, minHeight: 72)
            .glassEffect(live ? .regular.tint(.red) : .regular, in: .capsule)
            .contentShape(.capsule)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .updating($pressing) { _, pressing, _ in pressing = true }
                .onChanged {
                    if !touching {
                        touching = true
                        // The touch's own time: the app may only get to it a moment later.
                        down(at: $0.time)
                    }
                    if $0.translation.height < -110 { dictation.cancel() }
                }
                .onEnded { lift(at: $0.time) })
            #if DEBUG
            .task {
                let hold = UserDefaults.standard.double(forKey: "hold")
                guard hold > 0 else { return }
                try? await Task.sleep(for: .seconds(1)) // until the app is active; leaving it ends a dictation
                dictation.start()
                dictation.handsFree = UserDefaults.standard.bool(forKey: "tap")
                try? await Task.sleep(for: .seconds(hold))
                end()
            }
            #endif
            .onChange(of: pressing) { if !pressing { lift(at: .now) } }
            // The tap you feel means the mic is on.
            .sensoryFeedback(.impact, trigger: dictation.hearing) { _, hearing in hearing }
            .accessibilityAddTraits(.isButton)
            // VoiceOver can't hold: a double tap starts, another finishes.
            .accessibilityAction {
                down(at: .now)
                up(at: .now)
            }
            .overlay(alignment: .top) {
                Group {
                    if live { panel } else if waiting { ProgressView("Getting the speech model ready…").padding(24).glassEffect(in: .rect(cornerRadius: 34)) }
                }
                .frame(maxWidth: 420)
                .alignmentGuide(.top) { $0[.bottom] + 12 }
                .allowsHitTesting(handsFree)
            }
            .padding(.horizontal, 20)
            // Clear of the bottom edge, where iOS holds touches back in case they're a swipe home.
            .padding(.bottom, 16)
    }

    private var panel: some View {
        VStack(spacing: 14) {
            Text(dictation.started, style: .timer)
                .font(.title2.weight(.semibold).monospacedDigit())
            HStack(spacing: 4) {
                ForEach(dictation.levels.indices, id: \.self) { i in
                    // Speech peaks sit low on a straight scale; the root opens them up.
                    Capsule().fill(.red).frame(width: 4, height: 5 + 62 * CGFloat(min(1, dictation.levels[i]).squareRoot()))
                }
            }
            .frame(height: 70)
            .accessibilityHidden(true)
            if handsFree {
                Button("Cancel") { dictation.cancel() }.buttonStyle(.bordered)
            } else {
                Text("Release to finish. Slide up to cancel.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .padding(20)
        .frame(maxWidth: .infinity)
        .glassEffect(in: .rect(cornerRadius: 34))
    }

    private func down(at time: Date) {
        if live { return end() }
        dictation.start()
        if live { pressed = time }
    }

    private func lift(at time: Date) {
        guard touching else { return }
        touching = false
        up(at: time)
    }

    private func up(at time: Date) {
        defer { pressed = nil }
        guard live, let pressed else { return }
        if time.timeIntervalSince(pressed) < 0.35 { dictation.handsFree = true } else { end() }
    }

    private func end() {
        Task {
            if let note = await dictation.finish() { done(note) }
        }
    }
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Dictation.self) private var dictation
    @AppStorage("copy") private var copy = true
    @AppStorage("removeFillers") private var removeFillers = false
    @AppStorage("syncNotes") private var syncNotes = false
    @Environment(NoteStore.self) private var store

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Copy When Finished", isOn: $copy)
                    Toggle("Remove “Uh” and “Um”", isOn: $removeFillers)
                }
                Section {
                    Toggle("Sync Notes with iCloud", isOn: $syncNotes)
                        .onChange(of: syncNotes) { _, on in
                            if on { return _ = Task { await store.startSync() } }
                            do { try store.stopSync() } catch { store.problem = error.localizedDescription }
                        }
                    if syncNotes, store.sync == .unavailable {
                        Label("iCloud Drive isn’t available, so notes stay on this device for now.", systemImage: "exclamationmark.triangle")
                    }
                } footer: {
                    Text("Keeps your notes in a Tal Cual folder in iCloud Drive, the same on your Mac, iPhone and iPad.")
                }
                Section {
                    LabeledContent("Model Loaded In", value: dictation.loadResult)
                    LabeledContent("Last Dictation", value: dictation.lastResult ?? "None yet")
                } header: { Text("Speed Test") } footer: {
                    Text("Recordings are never saved or sent anywhere.")
                }
            }
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(role: .close) { dismiss() } }
        }
    }
}
