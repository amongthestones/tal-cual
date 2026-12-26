import Foundation
import Testing
@testable import Recado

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

@Test func aButtonStartsHandsFreeAndTheKeyEndsIt() {
    var logic = PressLogic()
    #expect(logic.startHandsFree() == .start)
    #expect(logic.release(at: 1) == .none)
    #expect(logic.press(at: 5) == .stopAndTranscribe)
    #expect(logic.startHandsFree() == .start)
    #expect(logic.escape() == .cancel)
}
