import Foundation
import Observation

/// One dictation from a history file.
struct HistoryEntry: Identifiable, Hashable {
    /// The file it's from (empty for this Mac's own) and its first line there. Times only go down to the
    /// minute, so they can't tell two entries apart.
    let id: String
    let line: Int
    let lineCount: Int
    let date: Date
    let text: String

    static let timestamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    /// Reads `[2026-10-30 09:12] text` lines. A line without a time belongs to the entry above it.
    static func parse(_ lines: [String], source: String = "") -> [HistoryEntry] {
        let starts = lines.indices.compactMap { index -> (line: Int, date: Date)? in
            let line = lines[index]
            guard line.hasPrefix("["), line.dropFirst(17).hasPrefix("] "),
                  let date = timestamp.date(from: String(line.dropFirst().prefix(16))) else { return nil }
            return (index, date)
        }
        return starts.enumerated().map { position, start in
            // The last line is what follows the final line break, not part of an entry.
            let end = position + 1 < starts.count ? starts[position + 1].line : max(start.line + 1, lines.count - 1)
            let text = lines[start.line..<end].joined(separator: "\n").dropFirst(19)
            return HistoryEntry(id: "\(source)/\(start.line)", line: start.line, lineCount: end - start.line, date: start.date,
                                text: text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}

extension [HistoryEntry] {
    /// Entries containing the search text, grouped by day, newest first.
    func days(matching search: String) -> [(day: Date, entries: [HistoryEntry])] {
        let found = filter { search.isEmpty || $0.text.localizedStandardContains(search) }
        return Dictionary(grouping: found) { Calendar.current.startOfDay(for: $0.date) }
            .map { ($0.key, $0.value) }.sorted { $0.day > $1.day }
    }
}

/// The History folder in iCloud Drive: one file per Mac, written only by that Mac, so they can't clash.
enum HistoryCloud {
    static func folder() -> URL? {
        FileManager.default.url(forUbiquityContainerIdentifier: NoteStore.container)?.appending(path: "Documents/History")
    }

    /// Every Mac's dictations, newest first, and the files still downloading.
    static func read(_ folder: URL) -> (entries: [HistoryEntry], waiting: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var entries: [HistoryEntry] = [], waiting: Set<String> = []
        for file in files where file.pathExtension == "txt" {
            let name = file.lastPathComponent
            // Reading one that isn't here would wait for the network.
            guard NoteStore.isDownloaded(file), let text = try? String(contentsOf: file, encoding: .utf8) else {
                try? FileManager.default.startDownloadingUbiquitousItem(at: file)
                waiting.insert(name)
                continue
            }
            // Newest first within a minute too: the sort below keeps the order of equal dates.
            entries += HistoryEntry.parse(text.components(separatedBy: "\n"), source: name).reversed()
        }
        let sorted = entries.enumerated().sorted { ($1.element.date, $0.offset) < ($0.element.date, $1.offset) }
        return (sorted.map(\.element), waiting)
    }
}
