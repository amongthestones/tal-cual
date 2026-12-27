import Foundation
import Testing
@testable import TalCual

@MainActor @Test func notesAreFilesAndFilesAreNotes() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = NoteStore(folder: folder)
    let first = try store.add("Uno")
    let second = try store.add("Dos")
    #expect(first.id != second.id)
    try store.update(first, text: "Uno, cambiado")
    #expect(try String(contentsOf: store.file(for: first), encoding: .utf8) == "Uno, cambiado\n")

    // Written by another app or device.
    try "From elsewhere\n".write(to: folder.appendingPathComponent("2026-01-02 03.04.05.md"), atomically: true, encoding: .utf8)
    try "Not a note".write(to: folder.appendingPathComponent("readme.md"), atomically: true, encoding: .utf8)
    store.reload()
    #expect(store.notes.map(\.text) == ["Dos", "Uno, cambiado", "From elsewhere"])
    #expect(store.days(matching: "elsewhere").flatMap(\.notes).map(\.text) == ["From elsewhere"])
}

@MainActor @Test func syncTakesNotesAlongAndLosesNone() async throws {
    let files = FileManager.default
    let base = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? files.removeItem(at: base) }
    let local = base.appendingPathComponent("Notes"), cloud = base.appendingPathComponent("Cloud")
    try files.createDirectory(at: cloud, withIntermediateDirectories: true)
    let old = "2026-01-02 03.04.05.md"
    // Another device's note, made in the same second as one here.
    try "Theirs\n".write(to: cloud.appendingPathComponent(old), atomically: true, encoding: .utf8)
    try files.createDirectory(at: local, withIntermediateDirectories: true)
    try "Mine\n".write(to: local.appendingPathComponent(old), atomically: true, encoding: .utf8)

    func texts(_ store: NoteStore, become expected: [String]) async throws {
        for _ in 0..<100 where store.notes.map(\.text) != expected { try await Task.sleep(for: .milliseconds(20)) }
        #expect(store.notes.map(\.text) == expected)
    }
    let store = NoteStore(folder: local, cloud: { cloud })
    await store.startSync()
    #expect(store.sync == .on)
    try await texts(store, become: ["Mine", "Theirs"])
    let kept = try files.contentsOfDirectory(atPath: base.path).first { $0.hasPrefix("Notes before iCloud") }
    #expect(files.fileExists(atPath: base.appendingPathComponent(try #require(kept)).appendingPathComponent(old).path))

    // An edit isn't undone by reading the folder before it's saved, and is saved on leaving.
    let mine = store.notes[0]
    try store.update(mine, text: "Mine, longer\n")
    store.reload()
    try await Task.sleep(for: .milliseconds(100))
    #expect(store.notes[0].text == "Mine, longer\n")
    store.saveNow()
    #expect(try String(contentsOf: store.file(for: mine), encoding: .utf8) == "Mine, longer\n\n")

    // Turning it off keeps a copy here and leaves iCloud's alone; turning it on again doubles nothing.
    try store.stopSync()
    #expect(store.notes.count == 2)
    #expect(try files.contentsOfDirectory(atPath: cloud.path).count == 2)
    await store.startSync()
    try await Task.sleep(for: .milliseconds(100))
    #expect(try files.contentsOfDirectory(atPath: cloud.path).count == 2)
}

@MainActor @Test func withoutICloudNotesStayHere() async throws {
    let local = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: local) }
    let store = NoteStore(folder: local, cloud: { nil })
    _ = try store.add("Uno")
    await store.startSync()
    #expect(store.sync == .unavailable)
    _ = try store.add("Dos")
    store.reload()
    #expect(store.notes.map(\.text) == ["Dos", "Uno"])
}

@Test func aButtonStartsHandsFreeAndTheKeyEndsIt() {
    var logic = PressLogic()
    #expect(logic.startHandsFree() == .start)
    #expect(logic.release(at: 1) == .none)
    #expect(logic.press(at: 5) == .stopAndTranscribe)
    #expect(logic.startHandsFree() == .start)
    #expect(logic.escape() == .cancel)
}
