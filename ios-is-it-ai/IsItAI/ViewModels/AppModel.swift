import SwiftUI
import UIKit

/// Aggregated numbers for the Home screen.
struct CheckStats {
    let total: Int
    let fakes: Int
    let weeklyFakeRate: Int
    let weeklyTotal: Int
    let streak: Int
}

/// The in-app verdict drop-down. iOS hides an app's own Dynamic Island while it's open,
/// so in-app checks show this matching banner instead.
struct VerdictBanner: Identifiable, Equatable {
    enum Kind: Equatable {
        case result(CheckRecord)
        case failed(String)

        var state: CheckActivityAttributes.ContentState {
            switch self {
            case .result(let record): .done(record)
            case .failed(let message): .failed(message)
            }
        }
    }

    let id: UUID = UUID()
    let kind: Kind
}

/// A fake verdict for "Send test to Island".
enum IslandTestKind: String, CaseIterable, Identifiable {
    case real, ai, deepfake, unclear, error

    var id: String { rawValue }

    var title: String {
        switch self {
        case .real: "Real"
        case .ai: "AI"
        case .deepfake: "Deepfake"
        case .unclear: "Unclear"
        case .error: "Error"
        }
    }

    var state: CheckActivityAttributes.ContentState {
        switch self {
        case .real: .sample(.real, tool: nil)
        case .ai: .sample(.ai, tool: "Midjourney")
        case .deepfake: .sample(.deepfake, tool: nil)
        case .unclear: .sample(.unclear, tool: nil)
        case .error: .failed("No connection. Try again in a moment.")
        }
    }
}

/// App-wide state: history, stats, in-app checks and the Island style.
@Observable
final class AppModel {
    var records: [CheckRecord] = []
    var isChecking: Bool = false
    var latestResult: CheckRecord?
    var banner: VerdictBanner?
    var hasUsedShortcut: Bool = false
    var lastShortcutRunAt: Date?
    var liveActivitiesEnabled: Bool = true
    /// The first-run guide covers the app until the shortcut has been used once (or the user skips it).
    var isOnboardingPresented: Bool = false
    /// How verdicts look in the Dynamic Island, Lock Screen and in-app banner. Saved on every change.
    var islandStyle: IslandStyle = .standard {
        didSet { IslandStyleStore.save(islandStyle) }
    }

    /// Shortcut is the old one-screenshot version and should be updated (see Setup).
    var shouldUpdateShortcut: Bool = false
    /// Smart Crop / Max Accuracy, mirrored from the App Group so the shortcut action follows them.
    var smartCrop: Bool = CheckSettings.smartCrop {
        didSet { CheckSettings.smartCrop = smartCrop }
    }
    var maxAccuracy: Bool = CheckSettings.maxAccuracy {
        didSet {
            CheckSettings.maxAccuracy = maxAccuracy
            shouldUpdateShortcut = SetupState.shouldUpdateShortcut
        }
    }
    /// Show the detector's real score instead of a clean 100%.
    var realPercentages: Bool = CheckSettings.realPercentages {
        didSet { CheckSettings.realPercentages = realPercentages }
    }

    let stressTest: StressTestRunner = StressTestRunner()
    let permissions: PermissionCenter = PermissionCenter()

    private var bannerDismissTask: Task<Void, Never>?

    init() {
        islandStyle = IslandStyleStore.load()
        reload()
        isOnboardingPresented = !SetupState.hasUsedShortcut
        ShortcutEvents.handler = { [weak self] kind in
            self?.handleShortcutResult(kind)
        }
    }

    func showOnboarding() {
        isOnboardingPresented = true
    }

    func finishOnboarding() {
        isOnboardingPresented = false
        Task { await requestPendingPermissionsOnLaunch() }
    }

    func resetIslandStyle() {
        withAnimation(.snappy) { islandStyle = .standard }
    }

    /// A shortcut check finished while the app is running. If the app is on screen, iOS hides our own
    /// Dynamic Island, so drop the matching banner here instead.
    private func handleShortcutResult(_ kind: VerdictBanner.Kind) {
        reload()
        guard UIApplication.shared.applicationState == .active else { return }
        playHaptic(for: kind)
        showBanner(kind)
    }

    func reload() {
        records = HistoryRepository.load()
        hasUsedShortcut = SetupState.hasUsedShortcut
        lastShortcutRunAt = SetupState.lastShortcutRunAt
        liveActivitiesEnabled = LiveActivityController.areActivitiesEnabled
        shouldUpdateShortcut = SetupState.shouldUpdateShortcut
    }

    /// Re-checks every permission (launch and each return to the app).
    func refreshPermissions() async {
        await permissions.refresh()
        liveActivitiesEnabled = permissions.liveActivitiesEnabled
    }

    /// On every launch: asks for anything iOS still lets the app ask for (notifications, Live Activities).
    /// The setup guide runs its own explained sequence, so this only covers people who skipped it or updated from an older build.
    func requestPendingPermissionsOnLaunch() async {
        await refreshPermissions()
        guard !isOnboardingPresented else { return }
        if permissions.notificationStatus == .notDetermined {
            try? await Task.sleep(for: .milliseconds(600))
            await permissions.requestNotifications()
        }
        if !permissions.hasRegisteredLiveActivities {
            await permissions.registerLiveActivities()
        }
        await refreshPermissions()
    }

    var stats: CheckStats {
        let calendar = Calendar.current
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let saved = records.filter { $0.verdict != .unclear }
        let week = saved.filter { $0.date >= weekAgo }
        let weekFakes = week.filter { $0.verdict.isFake }.count
        let rate = week.isEmpty ? 0 : Int((Double(weekFakes) / Double(week.count) * 100).rounded())
        return CheckStats(
            total: saved.count,
            fakes: saved.filter { $0.verdict.isFake }.count,
            weeklyFakeRate: rate,
            weeklyTotal: week.count,
            streak: streak(calendar: calendar)
        )
    }

    private func streak(calendar: Calendar) -> Int {
        let days = Set(records.map { calendar.startOfDay(for: $0.date) })
        var cursor = calendar.startOfDay(for: Date())
        if !days.contains(cursor) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor), days.contains(yesterday) else { return 0 }
            cursor = yesterday
        }
        var count = 0
        while days.contains(cursor) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return count
    }

    /// Checks an image from inside the app: drop-down verdict here, Live Activity for the Lock Screen.
    func check(imageData: Data, source: CheckSource) async {
        guard !isChecking else { return }
        isChecking = true
        HiveService.warmUp()
        let island = await LiveActivityController.start()
        do {
            let record = try await CheckEngine.check(imageData: imageData, source: source)
            reload()
            isChecking = false
            playHaptic(for: .result(record))
            showBanner(.result(record))
            if let activity = island.activity {
                LiveActivityController.deliver(activity, state: .done(record))
            }
        } catch {
            isChecking = false
            let message = (error as? LocalizedError)?.errorDescription ?? "Something went wrong. Try again."
            playHaptic(for: .failed(message))
            showBanner(.failed(message))
            if let activity = island.activity {
                LiveActivityController.deliver(activity, state: .failed(message))
            }
        }
    }

    /// Runs a real check on the bundled sample image so users can see a verdict in action.
    func runTestCheck() async {
        guard let image = UIImage(named: "woman_portrait_golden_hour"), let data = image.jpegData(compressionQuality: 0.9) else {
            showBanner(.failed("Sample image missing."))
            return
        }
        await check(imageData: data, source: .library)
    }

    /// Fires a fake verdict at the real Dynamic Island a few seconds from now, so there's time to leave the app
    /// (iOS hides an app's own Island while it's on screen). Returns a user-facing problem, or nil on success.
    func sendIslandTest(_ kind: IslandTestKind, delay: Duration = .seconds(4)) async -> String? {
        let began = ContinuousClock.now
        let island = await LiveActivityController.start(style: islandStyle)
        guard let activity = island.activity else {
            let outcome = island.outcome ?? .requestFailed
            DiagnosticsLog.record(PressEvent(
                date: Date(), trigger: .islandTest, screenshotKB: 0, intakeMs: 0, prepareMs: 0, detectorMs: nil,
                totalMs: elapsedMs(since: began), result: kind.title, island: outcome,
                liveActivitiesEnabled: liveActivitiesEnabled, appState: "foreground", error: island.error
            ))
            return outcome == .disabled
                ? "Live Activities are off for Is it AI?. Turn them on in Settings."
                : "iOS didn't allow a Live Activity right now. Try again in a moment."
        }
        let enabled = liveActivitiesEnabled
        LiveActivityController.deliver(activity, state: kind.state, after: delay) { outcome in
            DiagnosticsLog.record(PressEvent(
                date: Date(), trigger: .islandTest, screenshotKB: 0, intakeMs: 0, prepareMs: 0, detectorMs: nil,
                totalMs: elapsedMs(since: began), result: kind.title, island: outcome,
                liveActivitiesEnabled: enabled, appState: "test", error: nil
            ))
        }
        return nil
    }

    /// Tapping the banner opens the full verdict (saved results only).
    func openBanner() {
        guard let banner else { return }
        if case .result(let record) = banner.kind, record.verdict != .unclear {
            latestResult = record
        }
        dismissBanner()
    }

    func dismissBanner() {
        bannerDismissTask?.cancel()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { banner = nil }
    }

    func previewBanner(_ kind: IslandTestKind) {
        let banner: VerdictBanner.Kind
        switch kind {
        case .error:
            banner = .failed("No connection. Try again in a moment.")
        case .real, .ai, .deepfake, .unclear:
            let verdict: Verdict = kind == .real ? .real : kind == .ai ? .ai : kind == .deepfake ? .deepfake : .unclear
            // Sample scores so the "Show real percentages" preview reads plausibly.
            let scores: (ai: Double, fake: Double)
            switch verdict {
            case .real: scores = (0.04, 0.02)
            case .ai: scores = (0.68, 0.41)
            case .deepfake: scores = (0.47, 0.81)
            case .unclear: scores = (0.09, 0.04)
            }
            banner = .result(CheckRecord(
                id: UUID(), date: Date(), verdict: verdict, confidence: verdict.ringProgress, aiScore: scores.ai, deepfakeScore: scores.fake,
                likelyTool: verdict == .ai ? "Midjourney" : nil, source: .library
            ))
        }
        playHaptic(for: banner)
        showBanner(banner)
    }

    private func playHaptic(for kind: VerdictBanner.Kind) {
        switch kind {
        case .result(let record): Haptics.verdict(record.verdict, strength: islandStyle.haptics)
        case .failed: Haptics.failure(strength: islandStyle.haptics)
        }
    }

    private func showBanner(_ kind: VerdictBanner.Kind) {
        bannerDismissTask?.cancel()
        withAnimation(.spring(response: 0.5, dampingFraction: 0.68)) {
            banner = VerdictBanner(kind: kind)
        }
        let linger = islandStyle.lingerSeconds
        bannerDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(linger))
            guard !Task.isCancelled else { return }
            self?.dismissBanner()
        }
    }

    func delete(_ record: CheckRecord) {
        HistoryRepository.delete(record)
        withAnimation(.snappy) {
            records.removeAll { $0.id == record.id }
        }
    }

    func image(for record: CheckRecord) -> UIImage? {
        UIImage(contentsOfFile: HistoryRepository.imageURL(for: record).path)
    }

    /// The full screenshot behind a Smart Crop check, if one was kept.
    func fullImage(for record: CheckRecord) -> UIImage? {
        guard let url = HistoryRepository.fullImageURL(for: record) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
}
