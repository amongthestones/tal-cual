import Foundation
import Testing
@testable import Recado

@Test func movesVocalFilesWithoutReplacingNewerOnes() throws {
    let files = FileManager.default
    let base = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? files.removeItem(at: base) }
    let old = base.appendingPathComponent("Vocal"), new = base.appendingPathComponent("Recado")
    try files.createDirectory(at: old.appendingPathComponent("Models/nos-turbo-gl"), withIntermediateDirectories: true)
    try files.createDirectory(at: new, withIntermediateDirectories: true)
    try "old".write(to: old.appendingPathComponent("history.txt"), atomically: true, encoding: .utf8)
    try "log".write(to: old.appendingPathComponent("vocal.log"), atomically: true, encoding: .utf8)
    try "old".write(to: old.appendingPathComponent("replacements.txt"), atomically: true, encoding: .utf8)
    try "new".write(to: new.appendingPathComponent("replacements.txt"), atomically: true, encoding: .utf8)

    Storage.moveFiles(from: old, to: new)

    func read(_ url: URL) -> String? { try? String(contentsOf: url, encoding: .utf8) }
    #expect(read(new.appendingPathComponent("history.txt")) == "old")
    #expect(read(new.appendingPathComponent("recado.log")) == "log")
    #expect(files.fileExists(atPath: new.appendingPathComponent("Models/nos-turbo-gl").path))
    #expect(read(new.appendingPathComponent("replacements.txt")) == "new")
    // The one it couldn't move is left where it was.
    #expect(read(old.appendingPathComponent("replacements.txt")) == "old")
}
