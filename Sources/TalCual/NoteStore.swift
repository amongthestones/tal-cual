import Foundation
import Observation

struct Note: Identifiable, Hashable {
    let date: Date
    var text: String
    var id: Date { date }
}

/// One Markdown file per note, named by date. The files are the only copy; the list is read from them.
/// With sync on, the files are in Tal Cual's iCloud Drive folder instead of on this device.
@MainActor @Observable
final class NoteStore {
    enum Sync { case off, starting, on, unavailable }

    nonisolated static let container = "iCloud.com.amongthestones.recado"

    private(set) var notes: [Note] = []
    private(set) var sync = Sync.off { didSet { log("notes sync: \(sync)") } }
    /// A save or sync that failed in the background.
    var problem: String?
    /// Gets sync states and counts, never text.
    @ObservationIgnored var log: (String) -> Void = { _ in }

    @ObservationIgnored private(set) var folder: URL
    @ObservationIgnored private let local: URL
    @ObservationIgnored private let findCloud: @Sendable () -> URL?
    @ObservationIgnored private var watcher: CloudWatcher?
    /// Edits waiting to be written, so iCloud isn't sent every keystroke.
    @ObservationIgnored private var unsaved: [Note.ID: Task<Void, Never>] = [:]
    /// Counts changes made here, to throw away a reading of the folder that they overtook.
    @ObservationIgnored private var changes = 0
    @ObservationIgnored private var loading = false
    @ObservationIgnored private var logged = (notes: 0, waiting: 0)

    nonisolated private static var name: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return formatter
    }

    init(folder: URL = .documentsDirectory.appending(path: "Notes"),
         cloud: @escaping @Sendable () -> URL? = NoteStore.cloudFolder) {
        self.folder = folder
        local = folder
        findCloud = cloud
        reload()
    }

    /// Reads the folder again, for files added, changed or removed outside the app.
    func reload() {
        guard sync == .on else {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            show(Self.read(folder))
            return
        }
        // Asking iCloud about each file takes too long for the main thread.
        guard !loading else { return changes += 1 }
        loading = true
        let folder = folder, before = changes
        Task {
            let found = await Task.detached { Self.read(folder) }.value
            loading = false
            if changes == before { show(found) } else { reload() }
        }
    }

    private func show(_ found: (notes: [Note], waiting: Set<Date>)) {
        let known = Dictionary(notes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var list = found.notes.map { note in
            guard let mine = known[note.id] else { return note }
            // Keep what's being typed, and the line breaks at its end that the file reading drops.
            let same = mine.text.trimmingCharacters(in: .newlines) == note.text
            return unsaved[note.id] != nil || same ? mine : note
        }
        // Still downloading a newer version: show the one we had.
        list += found.waiting.compactMap { known[$0] }
        // Deleted elsewhere while being edited here: what's typed here stays.
        list += unsaved.keys.compactMap { id in list.contains { $0.id == id } ? nil : known[id] }
        list.sort { $0.date > $1.date }
        if list != notes { notes = list }
        if sync == .on, list.count != logged.notes || found.waiting.count != logged.waiting {
            logged = (list.count, found.waiting.count)
            log("notes in iCloud: \(list.count), waiting to download: \(found.waiting.count)")
        }
    }

    /// Notes containing the search text, grouped by day, newest first.
    func days(matching search: String) -> [(day: Date, notes: [Note])] {
        let found = notes.filter { search.isEmpty || $0.text.localizedStandardContains(search) }
        return Dictionary(grouping: found) { Calendar.current.startOfDay(for: $0.date) }
            .map { ($0.key, $0.value) }.sorted { $0.day > $1.day }
    }

    func add(_ text: String) throws -> Note {
        // Whole seconds, so the date survives the trip through the file name.
        let now = Date(timeIntervalSince1970: Date.now.timeIntervalSince1970.rounded(.down))
        let note = Note(date: try Self.place(text, at: now, in: folder, always: true), text: text)
        changes += 1
        notes.insert(note, at: 0)
        return note
    }

    func update(_ note: Note, text: String) throws {
        guard let index = notes.firstIndex(where: { $0.id == note.id }), notes[index].text != text else { return }
        notes[index].text = text
        changes += 1
        guard sync == .on else { return try Self.write(text, to: file(for: note)) }
        unsaved[note.id]?.cancel()
        unsaved[note.id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { self?.save(note.id) }
        }
    }

    /// Writes edits that are still waiting. Call it when the app or window is left.
    func saveNow() { unsaved.keys.forEach(save) }

    private func save(_ id: Note.ID) {
        unsaved.removeValue(forKey: id)?.cancel()
        guard let note = notes.first(where: { $0.id == id }) else { return }
        changes += 1
        do { try Self.write(note.text, to: file(for: note)) } catch { problem = "The note couldn’t be saved. \(error.localizedDescription)" }
    }

    func delete(_ note: Note) throws {
        unsaved.removeValue(forKey: note.id)?.cancel()
        try Self.coordinate(file(for: note), .forDeleting) { file in
            #if os(macOS)
            try FileManager.default.trashItem(at: file, resultingItemURL: nil)
            #else
            try FileManager.default.removeItem(at: file)
            #endif
        }
        changes += 1
        notes.removeAll { $0.id == note.id }
    }

    func file(for note: Note) -> URL { Self.file(note.date, in: folder) }

    // MARK: - iCloud

    /// Nil when this device isn't signed in to iCloud Drive, or the app was signed without iCloud.
    nonisolated static func cloudFolder() -> URL? {
        FileManager.default.url(forUbiquityContainerIdentifier: container)?.appending(path: "Documents/Notes")
    }

    /// Moves to the iCloud folder, taking along the notes on this device. Also run on every launch with
    /// sync on, which picks up notes made while iCloud wasn't available.
    func startSync() async {
        guard sync == .off || sync == .unavailable else { return }
        sync = .starting
        let find = findCloud
        let cloud = await Task.detached { find() }.value
        // Turned off again while waiting.
        guard sync == .starting else { return }
        guard let cloud else { return sync = .unavailable }
        do {
            try FileManager.default.createDirectory(at: cloud, withIntermediateDirectories: true)
            try copyLocalNotes(to: cloud)
        } catch {
            sync = .unavailable
            problem = "The notes couldn’t be copied to iCloud, so they’re still on this device. \(error.localizedDescription)"
            return
        }
        folder = cloud
        sync = .on
        changes += 1
        watcher = CloudWatcher(files: "*.md", changed: { [weak self] in self?.reload() }, accountChanged: { [weak self] in
            guard let self else { return }
            leaveCloud()
            Task { await self.startSync() }
        })
        reload()
    }

    /// Goes back to this device, with a copy of the notes. The ones in iCloud stay there.
    func stopSync() throws {
        if sync == .on {
            saveNow()
            try FileManager.default.createDirectory(at: local, withIntermediateDirectories: true)
            for note in notes { _ = try Self.place(note.text, at: note.date, in: local) }
        }
        leaveCloud()
    }

    private func leaveCloud() {
        watcher = nil
        folder = local
        sync = .off
        changes += 1
        reload()
    }

    /// The originals stay on this device, in a folder of their own.
    private func copyLocalNotes(to cloud: URL) throws {
        let found = Self.read(local).notes
        guard !found.isEmpty else { return }
        for note in found { _ = try Self.place(note.text, at: note.date, in: cloud) }
        let kept = local.deletingLastPathComponent().appending(path: "Notes before iCloud \(Self.name.string(from: .now))")
        try FileManager.default.moveItem(at: local, to: kept)
    }

    // MARK: - Files

    nonisolated private static func file(_ date: Date, in folder: URL) -> URL {
        folder.appending(path: name.string(from: date) + ".md")
    }

    /// The notes in a folder, and the dates of those iCloud hasn't downloaded yet.
    nonisolated private static func read(_ folder: URL) -> (notes: [Note], waiting: Set<Date>) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let name = name
        var notes: [Note] = [], waiting: Set<Date> = []
        for file in files where file.pathExtension == "md" {
            guard let date = name.date(from: file.deletingPathExtension().lastPathComponent) else { continue }
            // Reading one that isn't here would wait for the network.
            guard isDownloaded(file) else {
                try? FileManager.default.startDownloadingUbiquitousItem(at: file)
                waiting.insert(date)
                continue
            }
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            let note = Note(date: date, text: text.trimmingCharacters(in: .newlines))
            keepBothVersions(of: note, file, in: folder)
            notes.append(note)
        }
        return (notes, waiting)
    }

    nonisolated static func isDownloaded(_ file: URL) -> Bool {
        let status = try? file.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]).ubiquitousItemDownloadingStatus
        return status != .notDownloaded
    }

    /// When two devices changed the same note, iCloud picks one. The other becomes a note next to it.
    nonisolated private static func keepBothVersions(of note: Note, _ file: URL, in folder: URL) {
        for version in NSFileVersion.unresolvedConflictVersionsOfItem(at: file) ?? [] where version.hasLocalContents {
            guard let other = try? String(contentsOf: version.url, encoding: .utf8).trimmingCharacters(in: .newlines) else { continue }
            if other != note.text, (try? place(other, at: note.date, in: folder)) == nil { continue }
            version.isResolved = true
            try? version.remove()
        }
    }

    /// Writes a note at its date, or the first free second after it, never over another note. A note that's
    /// already there with the same text is left alone, unless `always` asks for a new one. Returns the date used.
    nonisolated private static func place(_ text: String, at date: Date, in folder: URL, always: Bool = false) throws -> Date {
        var date = date
        while FileManager.default.fileExists(atPath: file(date, in: folder).path) {
            let file = file(date, in: folder)
            if !always, isDownloaded(file), let there = try? String(contentsOf: file, encoding: .utf8),
               there.trimmingCharacters(in: .newlines) == text.trimmingCharacters(in: .newlines) { return date }
            date += 1
        }
        try write(text, to: file(date, in: folder))
        return date
    }

    nonisolated private static func write(_ text: String, to file: URL) throws {
        try coordinate(file, .forReplacing) { try (text + "\n").write(to: $0, atomically: true, encoding: .utf8) }
    }

    /// Takes turns with iCloud, which reads and replaces the same files.
    nonisolated static func coordinate(_ file: URL, _ options: NSFileCoordinator.WritingOptions, _ work: (URL) throws -> Void) throws {
        var refused: NSError?, failed: Error?
        NSFileCoordinator().coordinate(writingItemAt: file, options: options, error: &refused) { url in
            do { try work(url) } catch { failed = error }
        }
        if let error = refused ?? failed { throw error }
    }
}

/// Says when files arrive from another device, and downloads them.
@MainActor
final class CloudWatcher {
    private let query = NSMetadataQuery()
    private var observers: [NSObjectProtocol] = []

    init(files pattern: String, changed: @escaping @MainActor () -> Void, accountChanged: @escaping @MainActor () -> Void) {
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K LIKE %@", NSMetadataItemFSNameKey, pattern)
        let center = NotificationCenter.default
        for name in [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate] {
            observers.append(center.addObserver(forName: name, object: query, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.download()
                    changed()
                }
            })
        }
        observers.append(center.addObserver(forName: .NSUbiquityIdentityDidChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { accountChanged() }
        })
        query.start()
    }

    deinit {
        query.stop()
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    private func download() {
        query.disableUpdates()
        defer { query.enableUpdates() }
        for case let item as NSMetadataItem in query.results {
            guard item.value(forAttribute: NSMetadataUbiquitousItemDownloadingStatusKey) as? String != NSMetadataUbiquitousItemDownloadingStatusCurrent,
                  let file = item.value(forAttribute: NSMetadataItemURLKey) as? URL else { continue }
            try? FileManager.default.startDownloadingUbiquitousItem(at: file)
        }
    }
}

extension Date {
    /// "Today", "Yesterday" or the date.
    var dayName: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.doesRelativeDateFormatting = true
        return formatter.string(from: self)
    }
}
