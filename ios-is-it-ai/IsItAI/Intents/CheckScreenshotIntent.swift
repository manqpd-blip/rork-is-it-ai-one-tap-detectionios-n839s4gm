import AppIntents
import UIKit
import UniformTypeIdentifiers
import Foundation

/// The Shortcuts action: "Take Screenshot" (×2 for Max Accuracy) → "Check Screenshot".
/// Runs in the background and shows the verdict in the Dynamic Island, so you never leave the app you're in.
struct CheckScreenshotIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Check Screenshot"
    static let description = IntentDescription(
        "Checks an image for AI generation or deepfakes and shows the verdict in the Dynamic Island.",
        categoryName: "Detection"
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Screenshot", description: "The image to check, e.g. the output of Take Screenshot.", supportedContentTypes: [.image])
    var screenshot: IntentFile

    @Parameter(
        title: "Second Screenshot",
        description: "Optional. A second screenshot taken right after the first, used by Max Accuracy mode.",
        supportedContentTypes: [.image]
    )
    var secondScreenshot: IntentFile?

    static var parameterSummary: some ParameterSummary {
        Summary("Check \(\.$screenshot) for AI") {
            \.$secondScreenshot
        }
    }

    /// Never throws and returns no text: a thrown error or a returned value makes Shortcuts show
    /// an alert or banner over whatever you're looking at. Everything is shown in the Dynamic Island instead.
    func perform() async throws -> some IntentResult {
        let began = ContinuousClock.now
        let second = secondScreenshot
        let shortcutVersion = second == nil ? 1 : 2
        SetupState.markShortcutUsed(version: shortcutVersion)
        HiveService.warmUp()

        let style = IslandStyleStore.load()
        let smartCrop = CheckSettings.smartCrop
        let maxAccuracy = CheckSettings.maxAccuracy
        let liveEnabled = LiveActivityController.areActivitiesEnabled
        let appState = Self.describe(UIApplication.shared.applicationState)

        // "Checking…" goes up while the screenshot is cropped and compressed.
        let islandTask = Task { () -> (IslandStart, Int) in
            let start = await LiveActivityController.start(style: style)
            return (start, elapsedMs(since: began))
        }

        let data = screenshot.data
        let secondData = maxAccuracy ? second?.data : nil
        var event = PressEvent(
            date: Date(), trigger: .actionButton, screenshotKB: data.count / 1024,
            intakeMs: elapsedMs(since: began), prepareMs: 0, detectorMs: nil, totalMs: 0,
            result: "Error", island: .delivered,
            liveActivitiesEnabled: liveEnabled, appState: appState, error: nil
        )
        event.shortcutVersion = shortcutVersion

        let state: CheckActivityAttributes.ContentState
        do {
            let prepStart = ContinuousClock.now
            let prepared = try await CheckEngine.prepare(data, source: .shortcut, smartCrop: smartCrop)
            var secondUpload: Data?
            if let secondData {
                secondUpload = await CheckEngine.prepareSecond(secondData, matching: prepared)
            }
            event.prepareMs = elapsedMs(since: prepStart)
            event.decodeMs = prepared.decodeMs
            event.cropMs = prepared.cropMs
            event.encodeMs = prepared.encodeMs
            if let report = prepared.report {
                event.cropKind = report.info.method.tag
                event.cropReason = report.reason
                event.cropCandidates = report.candidates
                event.aiAsked = report.askedIntelligence
                event.aiAnswered = report.intelligenceAnswered
            } else {
                event.cropKind = smartCrop ? nil : "Smart Crop off"
            }

            let outcome = try await CheckEngine.analyze(prepared, second: secondUpload, source: .shortcut)
            event.detectorMs = outcome.detectorMs
            event.result = outcome.record.verdict.shortLabel
            if maxAccuracy {
                event.samplesRequested = outcome.samplesRequested
                event.samplesUsed = outcome.samplesUsed
                event.sampleResults = outcome.sampleResults
            }
            ShortcutEvents.publish(.result(outcome.record))
            state = .done(outcome.record)
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? "Something went wrong. Try again."
            event.error = message
            ShortcutEvents.publish(.failed(message))
            state = .failed(message)
        }

        let (island, islandMs) = await islandTask.value
        event.islandStartMs = islandMs
        event.island = island.outcome ?? .delivered
        if let islandError = island.error, event.error == nil {
            event.error = "Island: \(islandError)"
        }
        event.totalMs = elapsedMs(since: began)

        guard let activity = island.activity else {
            // Island blocked (Live Activities off, Low Power Mode…): send the verdict as a notification.
            if UIApplication.shared.applicationState != .active {
                event.notificationFired = await VerdictNotifier.send(state, style: style)
            }
            DiagnosticsLog.record(event)
            return .result()
        }

        let backup = BackupFlag()
        let pending = event
        LiveActivityController.deliver(
            activity,
            state: state,
            after: LiveActivityController.shortcutHandoff,
            onUpdate: { outcome in
                guard outcome != .delivered, UIApplication.shared.applicationState != .active else { return }
                Task { backup.fired = await VerdictNotifier.send(state, style: style) }
            },
            completion: { outcome in
                var finished = pending
                finished.island = outcome
                if backup.fired { finished.notificationFired = true }
                DiagnosticsLog.record(finished)
            }
        )
        return .result()
    }

    private static func describe(_ state: UIApplication.State) -> String {
        switch state {
        case .active: "foreground"
        case .inactive: "inactive"
        case .background: "background"
        @unknown default: "unknown"
        }
    }
}

/// Remembers whether the backup notification went out, for Diagnostics.
private final class BackupFlag: @unchecked Sendable {
    var fired = false
}

/// Registers the action with Siri and Spotlight.
struct IsItAIShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CheckScreenshotIntent(),
            phrases: [
                "\(.applicationName)",
                "Check with \(.applicationName)",
                "\(.applicationName) check"
            ],
            shortTitle: "Check Screenshot",
            systemImageName: "eye.fill"
        )
    }
}
