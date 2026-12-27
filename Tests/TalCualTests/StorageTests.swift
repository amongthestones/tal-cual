import Foundation
import Testing
@testable import TalCual

@Test func movesOldFilesWithoutReplacingNewerOnes() throws {
    let files = FileManager.default
    let base = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? files.removeItem(at: base) }
    let old = base.appendingPathComponent("Recado"), new = base.appendingPathComponent("Tal Cual")
    try files.createDirectory(at: old.appendingPathComponent("Models/nos-turbo-gl"), withIntermediateDirectories: true)
    try files.createDirectory(at: new.appendingPathComponent("Notes"), withIntermediateDirectories: true)
    try files.createDirectory(at: old.appendingPathComponent("Notes"), withIntermediateDirectories: true)
    try "note".write(to: old.appendingPathComponent("Notes/2026-01-02 03.04.05.md"), atomically: true, encoding: .utf8)
    try "old".write(to: old.appendingPathComponent("history.txt"), atomically: true, encoding: .utf8)
    try "log".write(to: old.appendingPathComponent("recado.log"), atomically: true, encoding: .utf8)
    try "old".write(to: old.appendingPathComponent("replacements.txt"), atomically: true, encoding: .utf8)
    try "new".write(to: new.appendingPathComponent("replacements.txt"), atomically: true, encoding: .utf8)

    Storage.moveFiles(from: old, to: new)

    func read(_ url: URL) -> String? { try? String(contentsOf: url, encoding: .utf8) }
    #expect(read(new.appendingPathComponent("history.txt")) == "old")
    #expect(read(new.appendingPathComponent("talcual.log")) == "log")
    #expect(files.fileExists(atPath: new.appendingPathComponent("Models/nos-turbo-gl").path))
    #expect(read(new.appendingPathComponent("replacements.txt")) == "new")
    #expect(read(new.appendingPathComponent("Notes/2026-01-02 03.04.05.md")) == "note")
    #expect(!files.fileExists(atPath: old.appendingPathComponent("Notes").path))
    // The one it couldn't move is left where it was.
    #expect(read(old.appendingPathComponent("replacements.txt")) == "old")
}
