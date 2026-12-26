import Foundation
import Observation

struct Note: Identifiable, Hashable {
    let date: Date
    var text: String
    var id: Date { date }
}

/// One Markdown file per note, named by date. The files are the only copy; the list is read from them.
@MainActor @Observable
final class NoteStore {
    private(set) var notes: [Note] = []
    @ObservationIgnored let folder: URL

    private static let name: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return formatter
    }()

    init(folder: URL = .documentsDirectory.appending(path: "Notes")) {
        self.folder = folder
        reload()
    }

    /// Reads the folder again, for files added, changed or removed outside the app.
    func reload() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let found = files.compactMap { (file) -> Note? in
            guard file.pathExtension == "md",
                  let date = Self.name.date(from: file.deletingPathExtension().lastPathComponent),
                  let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
            return Note(date: date, text: text.trimmingCharacters(in: .newlines))
        }.sorted { $0.date > $1.date }
        if found != notes { notes = found }
    }

    /// Notes containing the search text, grouped by day, newest first.
    func days(matching search: String) -> [(day: Date, notes: [Note])] {
        let found = notes.filter { search.isEmpty || $0.text.localizedStandardContains(search) }
        return Dictionary(grouping: found) { Calendar.current.startOfDay(for: $0.date) }
            .map { ($0.key, $0.value) }.sorted { $0.day > $1.day }
    }

    func add(_ text: String) throws -> Note {
        // Whole seconds, so the date survives the trip through the file name.
        var date = Date(timeIntervalSince1970: Date.now.timeIntervalSince1970.rounded(.down))
        while notes.contains(where: { $0.date == date }) { date += 1 }
        let note = Note(date: date, text: text)
        notes.insert(note, at: 0)
        try write(note)
        return note
    }

    func update(_ note: Note, text: String) throws {
        guard let index = notes.firstIndex(where: { $0.id == note.id }) else { return }
        notes[index].text = text
        try write(notes[index])
    }

    func delete(_ note: Note) throws {
        #if os(macOS)
        try FileManager.default.trashItem(at: file(for: note), resultingItemURL: nil)
        #else
        try FileManager.default.removeItem(at: file(for: note))
        #endif
        notes.removeAll { $0.id == note.id }
    }

    func file(for note: Note) -> URL {
        folder.appending(path: Self.name.string(from: note.date) + ".md")
    }

    private func write(_ note: Note) throws {
        try (note.text + "\n").write(to: file(for: note), atomically: true, encoding: .utf8)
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
