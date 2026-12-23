import Foundation
import Combine

/// Local film log: captions, tags, mood and shot notes stored in Documents as JSON.
/// Notes are also embedded into the saved photo metadata by `PhotoSaver`.
final class FilmLogStore: ObservableObject {
    static let shared = FilmLogStore()

    @Published private(set) var entries: [FilmLogEntry] = []

    private let fileURL: URL

    private init() {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        fileURL = directory.appendingPathComponent("framedgemini_film_log.json")
        load()
    }

    func add(_ entry: FilmLogEntry) {
        entries.insert(entry, at: 0)
        if entries.count > 200 {
            entries = Array(entries.prefix(200))
        }
        save()
    }

    func remove(_ entry: FilmLogEntry) {
        entries.removeAll { $0.id == entry.id }
        save()
    }

    func clear() {
        entries = []
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([FilmLogEntry].self, from: data) else {
            return
        }
        entries = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
