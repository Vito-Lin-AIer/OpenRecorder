import AppKit
import Foundation

@MainActor
final class RecordingLibrary: ObservableObject {
    struct Entry: Codable, Identifiable, Equatable {
        let id: UUID
        let url: URL
        let createdAt: Date

        init(url: URL, createdAt: Date = Date()) {
            id = UUID()
            self.url = url
            self.createdAt = createdAt
        }
    }

    @Published private(set) var entries: [Entry] = []
    private let fileURL: URL

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("OpenRecorder", isDirectory: true)
        fileURL = support.appendingPathComponent("recordings.json")
        load()
    }

    func add(_ url: URL) {
        entries.removeAll { $0.url == url }
        entries.insert(Entry(url: url), at: 0)
        entries = Array(entries.prefix(50))
        save()
    }

    func remove(_ entry: Entry) {
        entries.removeAll { $0.id == entry.id }
        save()
    }

    func reveal(_ entry: Entry) {
        NSWorkspace.shared.activateFileViewerSelecting([entry.url])
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([Entry].self, from: data) else { return }
        entries = decoded.filter { FileManager.default.fileExists(atPath: $0.url.path) }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(entries)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // History is best-effort and must never interrupt recording.
        }
    }
}
