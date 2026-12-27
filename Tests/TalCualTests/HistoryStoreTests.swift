import Foundation
import Testing
@testable import TalCual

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
    #expect(store.entries.days(matching: "").count == 3)
    #expect(store.entries.days(matching: "MEDIO").flatMap(\.entries).map(\.text) == ["Dos\ny medio"])

    let stale = store.entries[0]
    try store.delete(store.entries[1])
    #expect(try String(contentsOf: file, encoding: .utf8) == "[2026-01-02 09:12] Uno\n[2026-01-02 09:12] Uno\n[2026-01-04 11:00] [Tres]\n")
    // Its line has moved since it was read, so nothing else is deleted in its place.
    try store.delete(stale)
    #expect(store.entries.count == 3)
    try store.delete(store.entries[2])
    #expect(store.entries.map(\.text) == ["[Tres]", "Uno"])
}

@MainActor @Test func historyIsCopiedToICloudAndRemoved() async throws {
    let files = FileManager.default
    let base = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? files.removeItem(at: base) }
    let cloud = base.appendingPathComponent("Cloud"), file = base.appendingPathComponent("history.txt")
    try files.createDirectory(at: cloud, withIntermediateDirectories: true)
    try "[2026-01-02 09:12] Uno\n[2026-01-02 09:12] Dos\n".write(to: file, atomically: true, encoding: .utf8)
    try "[2026-01-02 09:30] Other Mac\n[2026-01-01 08:00] Old\n".write(to: cloud.appendingPathComponent("Mini.txt"), atomically: true, encoding: .utf8)

    let sync = HistorySync(file: file, cloud: { cloud })
    await sync.copy(on: true, name: "Air.txt")
    let read = HistoryCloud.read(cloud)
    #expect(read.entries.map(\.text) == ["Other Mac", "Dos", "Uno", "Old"])
    #expect(Set(read.entries.map(\.id)).count == 4)

    await sync.copy(on: false, name: "Air.txt")
    #expect(try files.contentsOfDirectory(atPath: cloud.path) == ["Mini.txt"])
    #expect(files.fileExists(atPath: file.path))
}
