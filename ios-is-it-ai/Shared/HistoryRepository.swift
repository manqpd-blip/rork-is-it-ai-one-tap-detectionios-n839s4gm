import Foundation

/// File-based history shared between the app, widget and share extension through the App Group.
nonisolated enum HistoryRepository {
    static let appGroup = "group.app.rork.98gleprbdzvyqm5uey1vf"

    static var rootURL: URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("History", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static var indexURL: URL { rootURL.appendingPathComponent("history.json") }

    static func imageURL(for record: CheckRecord) -> URL {
        rootURL.appendingPathComponent(record.imageFileName)
    }

    /// Full screenshot behind a cropped check, if one was kept.
    static func fullImageURL(for record: CheckRecord) -> URL? {
        guard record.crop?.isCropped == true else { return nil }
        let url = rootURL.appendingPathComponent(record.fullImageFileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func load() -> [CheckRecord] {
        guard let data = try? Data(contentsOf: indexURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let records = (try? decoder.decode([CheckRecord].self, from: data)) ?? []
        return records.sorted { $0.date > $1.date }
    }

    static func add(_ record: CheckRecord, imageData: Data, fullImageData: Data? = nil) {
        try? imageData.write(to: imageURL(for: record), options: .atomic)
        if let fullImageData {
            try? fullImageData.write(to: rootURL.appendingPathComponent(record.fullImageFileName), options: .atomic)
        }
        var records = load()
        records.insert(record, at: 0)
        save(records)
    }

    static func delete(_ record: CheckRecord) {
        try? FileManager.default.removeItem(at: imageURL(for: record))
        try? FileManager.default.removeItem(at: rootURL.appendingPathComponent(record.fullImageFileName))
        save(load().filter { $0.id != record.id })
    }

    private static func save(_ records: [CheckRecord]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(records) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }
}
