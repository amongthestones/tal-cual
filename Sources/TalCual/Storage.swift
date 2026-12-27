import Foundation

/// Where Tal Cual keeps its files: ~/Library/Application Support/Tal Cual.
enum Storage {
    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Tal Cual", isDirectory: true)
    /// Parakeet Ultra, for English and Spanish.
    static var model: URL { modelFolder("parakeet-ultra") }

    /// Nós's Galician Whisper turbo.
    static var galicianModel: URL { modelFolder("nos-turbo-gl") }

    /// Where a model is installed in Tal Cual's own folder.
    static func installedModelFolder(_ name: String) -> URL {
        folder.appendingPathComponent("Models/\(name)", isDirectory: true)
    }

    /// A model installed by the scripts or the Galician download, or else the
    /// copy bundled inside a release build.
    private static func modelFolder(_ name: String) -> URL {
        let installed = installedModelFolder(name)
        if FileManager.default.fileExists(atPath: installed.path) { return installed }
        return Bundle.main.resourceURL?.appendingPathComponent("Models/\(name)", isDirectory: true) ?? installed
    }
    static let replacements = folder.appendingPathComponent("replacements.txt")
    static let history = folder.appendingPathComponent("history.txt")

    /// Notes, one Markdown file each.
    static let notes = folder.appendingPathComponent("Notes", isDirectory: true)

    private static let replacementsHeader = """
        # Tal Cual replacements: one per line, what the model writes => what you want.
        # Whole words only. Capitals in the left side don't matter.
        # Edit here or in Tal Cual's Settings; changes apply to the next dictation.
        # Example: Coruna => Coruña


        """

    /// Makes the folder and a starter replacements file on first launch.
    static func prepare() {
        for name in ["Recado", "Vocal"] {
            moveFiles(from: folder.deletingLastPathComponent().appendingPathComponent(name, isDirectory: true), to: folder)
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: replacements.path) {
            saveReplacements([])
        }
    }

    /// The app was called Vocal, and Recado in version 0.3. Brings over everything in the old folder, and
    /// leaves there anything the new one already has its own copy of.
    static func moveFiles(from old: URL, to new: URL) {
        let files = FileManager.default
        guard let names = try? files.contentsOfDirectory(atPath: old.path) else { return }
        try? files.createDirectory(at: new, withIntermediateDirectories: true)
        for name in names {
            let from = old.appendingPathComponent(name)
            let to = new.appendingPathComponent(["vocal.log", "recado.log"].contains(name) ? log.lastPathComponent : name)
            // Fails, changing nothing, when the destination exists. Two folders are merged.
            if (try? files.moveItem(at: from, to: to)) == nil, from.isFolder, to.isFolder { moveFiles(from: from, to: to) }
        }
        // rmdir only removes empty folders.
        rmdir(old.path)
    }

    static func loadReplacements() -> [TextRules.Replacement] {
        guard let text = try? String(contentsOf: replacements, encoding: .utf8) else { return [] }
        return TextRules.parseReplacements(text)
    }

    /// Rewrites the file from the Settings table. Rows without a left side are skipped.
    static func saveReplacements(_ list: [TextRules.Replacement]) {
        let lines = list
            .filter { !$0.heard.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { "\($0.heard.trimmingCharacters(in: .whitespaces)) => \($0.written.trimmingCharacters(in: .whitespaces))" }
        let text = replacementsHeader + lines.joined(separator: "\n") + "\n"
        try? text.write(to: replacements, atomically: true, encoding: .utf8)
    }

    static let log = folder.appendingPathComponent("talcual.log")

    /// State changes and errors, never the dictated text.
    static func appendToLog(_ message: String) {
        append("[\(HistoryEntry.timestamp.string(from: Date()))] \(message)\n", to: log)
    }

    /// One line per dictation: `[2026-10-30 09:12] text`.
    static func appendToHistory(_ text: String) {
        append("[\(HistoryEntry.timestamp.string(from: Date()))] \(text)\n", to: history)
    }

    private static func append(_ line: String, to file: URL) {
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: file) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: file)
        }
    }
}

private extension URL {
    var isFolder: Bool { (try? resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false }
}
