import Foundation
import Observation

/// The dictations in history.txt, for the History list. The file stays the only copy.
@MainActor @Observable
final class HistoryStore {
    private(set) var entries: [HistoryEntry] = []
    @ObservationIgnored private let file: URL

    init(file: URL) {
        self.file = file
        reload()
    }

    /// Reads the file again. Newest first.
    func reload() {
        let found = Array(HistoryEntry.parse(lines()).reversed())
        if found != entries { entries = found }
    }

    func delete(_ entry: HistoryEntry) throws {
        var lines = lines()
        // If the file was edited elsewhere, the line numbers may have moved: show it as it is now instead.
        if HistoryEntry.parse(lines).contains(entry) {
            lines.removeSubrange(entry.line..<entry.line + entry.lineCount)
            try lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
        }
        reload()
    }

    private func lines() -> [String] {
        ((try? String(contentsOf: file, encoding: .utf8)) ?? "").components(separatedBy: "\n")
    }
}

/// Keeps a copy of this Mac's history.txt in iCloud Drive, for reading on the iPhone and iPad. The file on
/// the Mac stays the real one: the copy is replaced after each change, and removed when this is turned off.
@MainActor @Observable
final class HistorySync {
    private(set) var unavailable = false
    @ObservationIgnored private let file: URL
    @ObservationIgnored private let copier: Copier
    @ObservationIgnored private var waiting: Task<Void, Never>?

    init(file: URL, cloud: @escaping @Sendable () -> URL? = HistoryCloud.folder) {
        self.file = file
        copier = Copier(cloud: cloud)
    }

    static var isOn: Bool { UserDefaults.standard.bool(forKey: "syncHistory") }

    /// Named after the Mac, with a few letters so that two with the same name don't share a file.
    /// Kept, so renaming the Mac doesn't leave a second copy behind.
    private static var name: String {
        if let name = UserDefaults.standard.string(forKey: "historyFileName") { return name }
        let mac = (Host.current().localizedName ?? "Mac").replacingOccurrences(of: "/", with: "-")
        let name = "\(mac) \(UUID().uuidString.prefix(4)).txt"
        UserDefaults.standard.set(name, forKey: "historyFileName")
        return name
    }

    /// Brings the copy up to date in a moment. Call it after anything that may have changed the history.
    func update(after delay: Duration = .seconds(2)) {
        // Never turned on: there's no copy to remove either.
        guard Self.isOn || UserDefaults.standard.string(forKey: "historyFileName") != nil else { return }
        waiting?.cancel()
        waiting = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await copy(on: Self.isOn, name: Self.name)
        }
    }

    func copy(on: Bool, name: String) async {
        do {
            unavailable = try await copier.copy(on ? file : nil, name: name) == false
        } catch {
            unavailable = on
            Storage.appendToLog("history sync: \(error)")
        }
    }

    /// One copy at a time, off the main thread.
    private actor Copier {
        private let cloud: @Sendable () -> URL?
        private var sent: Data?

        init(cloud: @escaping @Sendable () -> URL?) { self.cloud = cloud }

        /// Without a file, removes the copy. Returns false when iCloud isn't available.
        func copy(_ file: URL?, name: String) throws -> Bool {
            guard let folder = cloud() else { return false }
            let target = folder.appending(path: name)
            guard let file else {
                sent = nil
                if FileManager.default.fileExists(atPath: target.path) {
                    try NoteStore.coordinate(target, .forDeleting) { try FileManager.default.removeItem(at: $0) }
                    Storage.appendToLog("history sync: copy removed")
                }
                return true
            }
            let data = FileManager.default.fileExists(atPath: file.path) ? try Data(contentsOf: file) : Data()
            guard data != sent else { return true }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try NoteStore.coordinate(target, .forReplacing) { try data.write(to: $0, options: .atomic) }
            sent = data
            Storage.appendToLog("history sync: copied, \(data.count) bytes")
            return true
        }
    }
}
