import SwiftUI
import UIKit

/// Hammers the full check → Dynamic Island pipeline N times in a row and reports what broke.
@Observable
final class StressTestRunner {
    static let runOptions: [Int] = [10, 25, 50, 100]
    /// How long each verdict stays up during a stress run.
    private static let runLinger: Duration = .milliseconds(700)
    private static let gap: Duration = .milliseconds(250)

    var runCount: Int = 25
    var mode: StressMode = .offline
    var isRunning: Bool = false
    var runs: [StressRun] = []
    var requested: Int = 0
    var lastReport: StressReport?
    var setupError: String?

    private var task: Task<Void, Never>?
    private var keepAlive: BackgroundKeepAlive?

    var progress: Double {
        requested == 0 ? 0 : Double(runs.count) / Double(requested)
    }

    func start() {
        guard !isRunning else { return }
        runs = []
        lastReport = nil
        setupError = nil
        requested = runCount
        isRunning = true
        UIApplication.shared.isIdleTimerDisabled = true
        keepAlive = BackgroundKeepAlive(name: "IsItAI.stress")
        let count = runCount
        let mode = mode
        task = Task { [weak self] in
            await self?.execute(count: count, mode: mode)
        }
    }

    func stop() {
        task?.cancel()
    }

    private func execute(count: Int, mode: StressMode) async {
        var sample: Data?
        if mode == .live {
            guard let image = UIImage(named: "woman_portrait_golden_hour"), let jpeg = ImagePreparer.jpeg(from: image) else {
                setupError = "Sample image missing."
                finish(mode: mode, stopped: true)
                return
            }
            sample = jpeg
        }
        for index in 1...count {
            if Task.isCancelled { break }
            let run = await runOnce(index: index, mode: mode, sample: sample)
            withAnimation(.snappy(duration: 0.25)) { runs.append(run) }
            if Task.isCancelled { break }
            try? await Task.sleep(for: Self.gap)
        }
        await LiveActivityController.endAll()
        finish(mode: mode, stopped: Task.isCancelled || runs.count < count)
    }

    private func runOnce(index: Int, mode: StressMode, sample: Data?) async -> StressRun {
        let began = ContinuousClock.now
        let island = await LiveActivityController.start()
        var detectorMs: Int?
        var failure: String?
        let result: String
        let state: CheckActivityAttributes.ContentState

        switch mode {
        case .offline:
            try? await Task.sleep(for: .milliseconds(200))
            let verdict = Verdict.allCases[(index - 1) % Verdict.allCases.count]
            state = .sample(verdict, tool: verdict == .ai ? "Midjourney" : nil)
            result = verdict.shortLabel
        case .live:
            let detectStart = ContinuousClock.now
            do {
                let record = try await CheckEngine.analyze(jpeg: sample ?? Data(), source: .library, save: false)
                detectorMs = elapsedMs(since: detectStart)
                state = .done(record)
                result = record.verdict.shortLabel
            } catch {
                detectorMs = elapsedMs(since: detectStart)
                let message = (error as? LocalizedError)?.errorDescription ?? "Unknown error"
                failure = message
                state = .failed(message)
                result = "Error"
            }
        }

        let verdictMs = elapsedMs(since: began)
        var outcome: IslandOutcome = island.outcome ?? .requestFailed
        if let activity = island.activity {
            outcome = await LiveActivityController.deliverAndWait(activity, state: state, linger: Self.runLinger, silent: true)
        }
        if failure == nil, let islandError = island.error {
            failure = "Island: \(islandError)"
        }
        return StressRun(index: index, totalMs: verdictMs, detectorMs: detectorMs, result: result, island: outcome, error: failure)
    }

    private func finish(mode: StressMode, stopped: Bool) {
        let report = StressReport(date: Date(), mode: mode, requested: requested, runs: runs, wasStopped: stopped)
        if !runs.isEmpty {
            DiagnosticsLog.save(report)
        }
        lastReport = report
        isRunning = false
        task = nil
        UIApplication.shared.isIdleTimerDisabled = false
        keepAlive?.finish()
        keepAlive = nil
        if report.successRate == 100 {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }
}
