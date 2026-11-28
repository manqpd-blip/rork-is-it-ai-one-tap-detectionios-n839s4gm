import Foundation

/// What started a logged check.
nonisolated enum PressTrigger: String, Codable, Sendable {
    case actionButton
    case islandTest

    var label: String {
        switch self {
        case .actionButton: "Action Button / Shortcut"
        case .islandTest: "Island test"
        }
    }
}

/// One real shortcut press, as captured by the recorder.
nonisolated struct PressEvent: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var date: Date
    var trigger: PressTrigger
    var screenshotKB: Int
    /// Reading the screenshot handed over by Shortcuts.
    var intakeMs: Int
    /// Downscaling + compressing.
    var prepareMs: Int
    var detectorMs: Int?
    var totalMs: Int
    /// Verdict label, or "Error".
    var result: String
    var island: IslandOutcome
    var liveActivitiesEnabled: Bool
    var appState: String
    var error: String?

    // Added in build 5. Optional so older logs still load.
    /// "Checking" Island on screen.
    var islandStartMs: Int? = nil
    /// Full-resolution decode of the screenshot (Smart Crop only).
    var decodeMs: Int? = nil
    var cropMs: Int? = nil
    var encodeMs: Int? = nil
    /// Crop method tag, e.g. "Video frame" or "Full screen".
    var cropKind: String? = nil
    /// Why Smart Crop chose what it did.
    var cropReason: String? = nil
    var cropCandidates: Int? = nil
    var aiAsked: Bool? = nil
    var aiAnswered: Bool? = nil
    /// Max Accuracy: screenshots requested / used, and each one's verdict label.
    var samplesRequested: Int? = nil
    var samplesUsed: Int? = nil
    var sampleResults: [String]? = nil
    var notificationFired: Bool? = nil
    /// 1 = original one-screenshot shortcut, 2 = two-screenshot shortcut.
    var shortcutVersion: Int? = nil

    var isSuccess: Bool { error == nil && (island.isSuccess || notificationFired == true) }

    /// Step-by-step timing: intake → island → decode → crop → encode → detector → total.
    var timelineLine: String {
        if trigger == .islandTest { return "\(totalMs) ms total" }
        var parts: [String] = ["intake \(intakeMs)"]
        if let islandStartMs { parts.append("island \(islandStartMs)") }
        if let decodeMs { parts.append("decode \(decodeMs)") }
        if let cropMs { parts.append("crop \(cropMs)") }
        if let encodeMs { parts.append("encode \(encodeMs)") }
        if decodeMs == nil && cropMs == nil && encodeMs == nil { parts.append("prep \(prepareMs)") }
        parts.append("detector \(detectorMs.map(String.init) ?? "—")")
        return parts.joined(separator: " → ") + " · \(totalMs) ms · \(screenshotKB) KB"
    }

    /// e.g. "Crop: Video frame · 4 candidates · AI asked, answered".
    var cropLine: String? {
        guard let cropKind else { return nil }
        var parts = ["Crop: \(cropKind)"]
        if let cropCandidates { parts.append("\(cropCandidates) candidate\(cropCandidates == 1 ? "" : "s")") }
        if aiAsked == true { parts.append(aiAnswered == true ? "AI asked, answered" : "AI asked, no answer") }
        if let cropReason, !cropReason.isEmpty { parts.append(cropReason) }
        return parts.joined(separator: " · ")
    }

    /// e.g. "Max Accuracy 2 of 2: 100% AI, 100% AI".
    var samplesLine: String? {
        guard let samplesRequested, samplesRequested > 1 else { return nil }
        var line = "Max Accuracy \(samplesUsed ?? 0) of \(samplesRequested)"
        if let sampleResults, !sampleResults.isEmpty { line += ": " + sampleResults.joined(separator: ", ") }
        return line
    }

    var extrasLine: String? {
        var parts: [String] = []
        if notificationFired == true { parts.append("backup notification sent") }
        if let shortcutVersion { parts.append("shortcut v\(shortcutVersion)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

nonisolated enum StressMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case offline, live

    var id: String { rawValue }

    var title: String {
        switch self {
        case .offline: "Offline"
        case .live: "Live"
        }
    }
}

/// One iteration of a stress test.
nonisolated struct StressRun: Codable, Identifiable, Hashable, Sendable {
    let index: Int
    let totalMs: Int
    let detectorMs: Int?
    let result: String
    let island: IslandOutcome
    let error: String?

    var id: Int { index }
    var isSuccess: Bool { error == nil && island.isSuccess }
    var isSlow: Bool { totalMs > StressReport.slowThresholdMs }
}

/// A finished (or stopped) stress test.
nonisolated struct StressReport: Codable, Identifiable, Hashable, Sendable {
    static let slowThresholdMs = 4000

    var id: UUID = UUID()
    let date: Date
    let mode: StressMode
    let requested: Int
    let runs: [StressRun]
    let wasStopped: Bool

    var passed: Int { runs.filter(\.isSuccess).count }
    var successRate: Int { runs.isEmpty ? 0 : Int((Double(passed) / Double(runs.count) * 100).rounded()) }
    var averageMs: Int { runs.isEmpty ? 0 : runs.map(\.totalMs).reduce(0, +) / runs.count }
    var slowestMs: Int { runs.map(\.totalMs).max() ?? 0 }
    var islandDelivered: Int { runs.filter { $0.island.isSuccess }.count }
    var islandFailed: Int { runs.count - islandDelivered }
    var errors: Int { runs.filter { $0.error != nil }.count }
}

extension Notification.Name {
    static let diagnosticsDidChange = Notification.Name("IsItAI.diagnosticsDidChange")
}

/// File-backed diagnostics stored in the App Group. Never contains images or keys.
nonisolated enum DiagnosticsLog {
    private static let recorderKey = "diagnostics.recorderEnabled"
    private static let maxPresses = 300
    private static let maxReports = 12

    private static var defaults: UserDefaults? { UserDefaults(suiteName: HistoryRepository.appGroup) }

    private static var folder: URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: HistoryRepository.appGroup)
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("Diagnostics", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static var pressesURL: URL { folder.appendingPathComponent("presses.json") }
    private static var reportsURL: URL { folder.appendingPathComponent("stress.json") }

    static var isRecorderEnabled: Bool {
        get { defaults?.object(forKey: recorderKey) as? Bool ?? true }
        set { defaults?.set(newValue, forKey: recorderKey) }
    }

    static func loadPresses() -> [PressEvent] { read([PressEvent].self, from: pressesURL) ?? [] }

    static func loadReports() -> [StressReport] { read([StressReport].self, from: reportsURL) ?? [] }

    /// Adds a press if the recorder is on.
    static func record(_ event: PressEvent) {
        guard isRecorderEnabled else { return }
        var presses = loadPresses()
        presses.insert(event, at: 0)
        write(Array(presses.prefix(maxPresses)), to: pressesURL)
        notify()
    }

    static func save(_ report: StressReport) {
        var reports = loadReports()
        reports.insert(report, at: 0)
        write(Array(reports.prefix(maxReports)), to: reportsURL)
        notify()
    }

    static func clear() {
        try? FileManager.default.removeItem(at: pressesURL)
        try? FileManager.default.removeItem(at: reportsURL)
        notify()
    }

    private static func notify() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .diagnosticsDidChange, object: nil)
        }
    }

    private static func read<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    private static func write<T: Encodable>(_ value: T, to url: URL) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

