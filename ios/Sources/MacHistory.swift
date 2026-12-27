import SwiftUI

/// What you've dictated on your Macs, when "Show history on iPhone and iPad" is on there. Only for reading:
/// each file belongs to its Mac.
@MainActor @Observable
final class MacHistory {
    private(set) var entries: [HistoryEntry] = []
    @ObservationIgnored private var folder: URL?
    @ObservationIgnored private var watcher: CloudWatcher?
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored var log: (String) -> Void = { _ in }

    func reload() {
        let previous = reading
        reading = Task {
            // In turn, so an older reading can't replace a newer one.
            await previous?.value
            #if DEBUG
            // `-historyFolder <path>`: simulators have no iCloud.
            if let path = UserDefaults.standard.string(forKey: "historyFolder") { folder = URL(filePath: path) }
            #endif
            let known = folder
            guard let folder = await Task.detached(operation: { known ?? HistoryCloud.folder() }).value else { return }
            self.folder = folder
            if watcher == nil {
                watcher = CloudWatcher(files: "*.txt", changed: { [weak self] in self?.reload() }, accountChanged: { [weak self] in
                    self?.folder = nil
                    self?.watcher = nil
                    self?.entries = []
                    self?.reload()
                })
            }
            let found = await Task.detached { HistoryCloud.read(folder) }.value
            // While a newer version downloads, keep showing what was there.
            if !found.waiting.isEmpty, !entries.isEmpty { return }
            guard found.entries != entries else { return }
            entries = found.entries
            log("history from Macs: \(entries.count)")
        }
    }
}

struct HistoryDetail: View {
    let entry: HistoryEntry
    let saveAsNote: () -> Void

    var body: some View {
        ScrollView {
            Text(entry.text)
                .font(.title3)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Lines up with the text of a note, which TextEditor insets by 5.
                .padding(.horizontal, 17)
                .padding(.vertical, 8)
        }
        .navigationTitle("\(entry.date.dayName), \(entry.date.formatted(.dateTime.hour().minute()))")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Save as Note", systemImage: "note.text.badge.plus", action: saveAsNote)
                Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = entry.text }
                ShareLink(item: entry.text)
            }
        }
    }
}
