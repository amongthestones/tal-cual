import Foundation
import Testing
@testable import Recado

@MainActor @Test func historyReadsAndDeletesEntries() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let store = HistoryStore(file: file)
    #expect(store.entries.isEmpty)

    // Two in the same minute, with the same words, and one over two lines.
    try "[2026-01-02 09:12] Uno\n[2026-01-02 09:12] Uno\n[2026-01-03 10:00] Dos\ny medio\n[2026-01-04 11:00] [Tres]\n"
        .write(to: file, atomically: true, encoding: .utf8)
    store.reload()
    #expect(store.entries.map(\.text) == ["[Tres]", "Dos\ny medio", "Uno", "Uno"])
    #expect(store.days(matching: "").count == 3)
    #expect(store.days(matching: "MEDIO").flatMap(\.entries).map(\.text) == ["Dos\ny medio"])

    let stale = store.entries[0]
    try store.delete(store.entries[1])
    #expect(try String(contentsOf: file, encoding: .utf8) == "[2026-01-02 09:12] Uno\n[2026-01-02 09:12] Uno\n[2026-01-04 11:00] [Tres]\n")
    // Its line has moved since it was read, so nothing else is deleted in its place.
    try store.delete(stale)
    #expect(store.entries.count == 3)
    try store.delete(store.entries[2])
    #expect(store.entries.map(\.text) == ["[Tres]", "Uno"])
}
