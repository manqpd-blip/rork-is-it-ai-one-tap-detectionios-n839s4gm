import UIKit

/// Builds the shareable debug report: a readable .txt and a raw .json. Never includes images or the detector key.
enum DebugExport {
    nonisolated struct Bundle: Codable {
        let generatedAt: Date
        let device: String
        let deviceModel: String
        let iosVersion: String
        let appVersion: String
        let appBuild: String
        let liveActivitiesEnabled: Bool
        let shortcutName: String
        let shortcutEverUsed: Bool
        let lastShortcutRunAt: Date?
        let recorderEnabled: Bool
        let smartCrop: Bool
        let maxAccuracy: Bool
        let appleIntelligence: String
        let lastShortcutVersion: Int?
        let islandStyle: IslandStyle
        let stressReports: [StressReport]
        let presses: [PressEvent]
    }

    /// Writes both files to a temporary folder and returns their URLs.
    static func makeFiles() -> [URL] {
        let bundle = collect()
        let stamp = fileStamp.string(from: bundle.generatedAt)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("IsItAI-Debug", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        var urls: [URL] = []
        let textURL = folder.appendingPathComponent("IsItAI-Debug-\(stamp).txt")
        if (try? text(for: bundle).data(using: .utf8)?.write(to: textURL, options: .atomic)) != nil {
            urls.append(textURL)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let jsonURL = folder.appendingPathComponent("IsItAI-Debug-\(stamp).json")
        if let data = try? encoder.encode(bundle), (try? data.write(to: jsonURL, options: .atomic)) != nil {
            urls.append(jsonURL)
        }
        return urls
    }

    private static func collect() -> Bundle {
        let info = Foundation.Bundle.main.infoDictionary
        return Bundle(
            generatedAt: Date(),
            device: UIDevice.current.model,
            deviceModel: machineIdentifier(),
            iosVersion: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)",
            appVersion: info?["CFBundleShortVersionString"] as? String ?? "?",
            appBuild: info?["CFBundleVersion"] as? String ?? "?",
            liveActivitiesEnabled: LiveActivityController.areActivitiesEnabled,
            shortcutName: SetupState.shortcutName,
            shortcutEverUsed: SetupState.hasUsedShortcut,
            lastShortcutRunAt: SetupState.lastShortcutRunAt,
            recorderEnabled: DiagnosticsLog.isRecorderEnabled,
            smartCrop: CheckSettings.smartCrop,
            maxAccuracy: CheckSettings.maxAccuracy,
            appleIntelligence: String(describing: IntelligenceSupport.status),
            lastShortcutVersion: SetupState.lastShortcutVersion,
            islandStyle: IslandStyleStore.load(),
            stressReports: DiagnosticsLog.loadReports(),
            presses: DiagnosticsLog.loadPresses()
        )
    }

    private static func text(for bundle: Bundle) -> String {
        var lines: [String] = []
        lines.append("IS IT AI? — DEBUG REPORT")
        lines.append("Generated: \(readable.string(from: bundle.generatedAt))")
        lines.append("")
        lines.append("DEVICE")
        lines.append("  \(bundle.device) (\(bundle.deviceModel)) · \(bundle.iosVersion)")
        lines.append("  App \(bundle.appVersion) (build \(bundle.appBuild))")
        lines.append("  Live Activities: \(bundle.liveActivitiesEnabled ? "ON" : "OFF")")
        lines.append("  Shortcut \"\(bundle.shortcutName)\": \(bundle.shortcutEverUsed ? "used" : "never used")")
        if let last = bundle.lastShortcutRunAt {
            lines.append("  Last shortcut run: \(readable.string(from: last))")
        }
        lines.append("  Press recorder: \(bundle.recorderEnabled ? "on" : "off")")
        lines.append("  Shortcut version: \(bundle.lastShortcutVersion.map { "v\($0)" } ?? "unknown")")
        lines.append("")
        lines.append("CHECKING")
        lines.append("  Smart Crop: \(bundle.smartCrop ? "on" : "off") · Apple Intelligence: \(bundle.appleIntelligence)")
        lines.append("  Max Accuracy: \(bundle.maxAccuracy ? "on" : "off")")
        lines.append("")
        lines.append("ISLAND STYLE")
        lines.append("  \(bundle.islandStyle.summary)")
        lines.append("")
        lines.append("STRESS TESTS (\(bundle.stressReports.count))")
        if bundle.stressReports.isEmpty { lines.append("  none") }
        for report in bundle.stressReports {
            lines.append("  \(readable.string(from: report.date)) · \(report.mode.title) · \(report.runs.count)/\(report.requested) runs\(report.wasStopped ? " (stopped)" : "")")
            lines.append("    success \(report.successRate)% · avg \(report.averageMs) ms · slowest \(report.slowestMs) ms")
            lines.append("    island delivered \(report.islandDelivered) · failed \(report.islandFailed) · errors \(report.errors)")
            for run in report.runs where !run.isSuccess {
                lines.append("    ✗ run \(run.index): \(run.result) · island \(run.island.label)\(run.error.map { " · \($0)" } ?? "")")
            }
        }
        lines.append("")
        lines.append("ACTION BUTTON PRESSES (\(bundle.presses.count))")
        if bundle.presses.isEmpty { lines.append("  none recorded") }
        for press in bundle.presses {
            lines.append("  \(readable.string(from: press.date)) · \(press.trigger.label) · \(press.result) · \(press.totalMs) ms")
            lines.append("    \(press.timelineLine)")
            lines.append("    island \(press.island.label) · live activities \(press.liveActivitiesEnabled ? "on" : "off") · app \(press.appState)")
            for extra in [press.cropLine, press.samplesLine, press.extrasLine].compactMap({ $0 }) {
                lines.append("    \(extra)")
            }
            if let error = press.error {
                lines.append("    error: \(error)")
            }
        }
        return lines.joined(separator: "\n")
    }

    private static func machineIdentifier() -> String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { buffer in
            String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    private static let readable: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    private static let fileStamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()
}
