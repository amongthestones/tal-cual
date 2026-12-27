import Foundation
import Observation

/// One dictation from history.txt.
struct HistoryEntry: Identifiable, Hashable {
    /// Its first line in the file. Times only go down to the minute, so they can't tell two entries apart.
    let id: Int
    let lineCount: Int
    let date: Date
    let text: String
}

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
        let found = Array(Self.parse(lines()).reversed())
        if found != entries { entries = found }
    }

    /// Entries containing the search text, grouped by day, newest first.
    func days(matching search: String) -> [(day: Date, entries: [HistoryEntry])] {
        let found = entries.filter { search.isEmpty || $0.text.localizedStandardContains(search) }
        return Dictionary(grouping: found) { Calendar.current.startOfDay(for: $0.date) }
            .map { ($0.key, $0.value) }.sorted { $0.day > $1.day }
    }

    func delete(_ entry: HistoryEntry) throws {
        var lines = lines()
        // If the file was edited elsewhere, the line numbers may have moved: show it as it is now instead.
        if Self.parse(lines).contains(entry) {
            lines.removeSubrange(entry.id..<entry.id + entry.lineCount)
            try lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
        }
        reload()
    }

    private func lines() -> [String] {
        ((try? String(contentsOf: file, encoding: .utf8)) ?? "").components(separatedBy: "\n")
    }

    /// Reads `[2026-10-30 09:12] text` lines. A line without a time belongs to the entry above it.
    static func parse(_ lines: [String]) -> [HistoryEntry] {
        let starts = lines.indices.compactMap { index -> (line: Int, date: Date)? in
            let line = lines[index]
            guard line.hasPrefix("["), line.dropFirst(17).hasPrefix("] "),
                  let date = Storage.timestamp.date(from: String(line.dropFirst().prefix(16))) else { return nil }
            return (index, date)
        }
        return starts.enumerated().map { position, start in
            // The last line is what follows the final line break, not part of an entry.
            let end = position + 1 < starts.count ? starts[position + 1].line : max(start.line + 1, lines.count - 1)
            let text = lines[start.line..<end].joined(separator: "\n").dropFirst(19)
            return HistoryEntry(id: start.line, lineCount: end - start.line, date: start.date,
                                text: text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}
