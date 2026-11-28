import ActivityKit
import Foundation

/// What happened when we tried to put a verdict in the Dynamic Island.
nonisolated enum IslandOutcome: String, Codable, Sendable {
    case delivered
    case disabled
    case requestFailed
    case endedEarly

    var label: String {
        switch self {
        case .delivered: "Delivered"
        case .disabled: "Live Activities off"
        case .requestFailed: "Blocked by iOS"
        case .endedEarly: "Ended early"
        }
    }

    var isSuccess: Bool { self == .delivered }
}

/// Result of asking iOS for a new check activity.
struct IslandStart: @unchecked Sendable {
    let activity: Activity<CheckActivityAttributes>?
    let outcome: IslandOutcome?
    let error: String?
}

/// Starts, updates and ends the Dynamic Island / Lock Screen check activity.
enum LiveActivityController {
    typealias CheckActivity = Activity<CheckActivityAttributes>

    /// Pause between the shortcut finishing and the verdict alert. When a shortcut runs, the Shortcuts app
    /// shows its own progress/"done" tick in the Dynamic Island; firing our alert after that clears means
    /// nothing competes with the verdict for the expanded Island.
    static let shortcutHandoff: Duration = .milliseconds(650)

    /// Silent alert sound bundled with the app, used when the alert sound is turned off.
    private static let silentSound = "silence.caf"

    /// Whether the user allows Live Activities for this app (Settings → Is it AI? → Live Activities).
    static var areActivitiesEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    /// Shows "Checking…" right away, in the style chosen in Advanced Settings.
    static func start(style: IslandStyle = IslandStyleStore.load()) async -> IslandStart {
        await endAll()
        guard areActivitiesEnabled else {
            return IslandStart(activity: nil, outcome: .disabled, error: nil)
        }
        let content = ActivityContent(
            state: CheckActivityAttributes.ContentState.checking,
            staleDate: Date().addingTimeInterval(90),
            relevanceScore: 100
        )
        do {
            let activity = try CheckActivity.request(
                attributes: CheckActivityAttributes(startedAt: Date(), style: style),
                content: content,
                pushType: nil
            )
            return IslandStart(activity: activity, outcome: nil, error: nil)
        } catch {
            print("Live Activity request failed: \(error.localizedDescription)")
            return IslandStart(activity: nil, outcome: .requestFailed, error: error.localizedDescription)
        }
    }

    /// Pushes the result as an alerting update — that's what makes iOS expand the Dynamic Island
    /// (or drop a banner on iPhones without one) — then clears it after the chosen linger.
    /// Returns immediately; extra background time keeps the app alive until the activity ends.
    static func deliver(
        _ activity: CheckActivity,
        state: CheckActivityAttributes.ContentState,
        after delay: Duration = .zero,
        onUpdate: ((IslandOutcome) -> Void)? = nil,
        completion: ((IslandOutcome) -> Void)? = nil
    ) {
        let keepAlive = BackgroundKeepAlive(name: "IsItAI.verdict")
        Task {
            let outcome = await deliverAndWait(activity, state: state, after: delay, onUpdate: onUpdate)
            completion?(outcome)
            keepAlive.finish()
        }
    }

    /// Same as `deliver`, but waits for the full show → linger → clear cycle. Used by the stress test.
    static func deliverAndWait(
        _ activity: CheckActivity,
        state: CheckActivityAttributes.ContentState,
        after delay: Duration = .zero,
        linger: Duration? = nil,
        silent: Bool = false,
        onUpdate: ((IslandOutcome) -> Void)? = nil
    ) async -> IslandOutcome {
        if delay > .zero {
            try? await Task.sleep(for: delay)
        }
        guard activity.activityState == .active else {
            onUpdate?(.endedEarly)
            return .endedEarly
        }
        let style = activity.attributes.style
        let sound: AlertConfiguration.AlertSound = (silent || !style.alertSound) ? .named(silentSound) : .default
        let alert = AlertConfiguration(title: alertTitle(for: state, style: style), body: alertBody(for: state, style: style), sound: sound)
        await activity.update(
            ActivityContent(state: state, staleDate: Date().addingTimeInterval(60), relevanceScore: 100),
            alertConfiguration: alert
        )
        let outcome: IslandOutcome = activity.activityState == .active ? .delivered : .endedEarly
        onUpdate?(outcome)
        try? await Task.sleep(for: linger ?? .seconds(style.lingerSeconds))
        if activity.activityState == .active {
            await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .immediate)
        }
        return outcome
    }

    /// Ends activities left over from a check that never finished (e.g. the app was suspended mid-check).
    static func endStale(olderThan age: TimeInterval = 90) async {
        for activity in CheckActivity.activities where Date().timeIntervalSince(activity.attributes.startedAt) > age {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    static func endAll() async {
        for activity in CheckActivity.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private static func alertTitle(for state: CheckActivityAttributes.ContentState, style: IslandStyle) -> LocalizedStringResource {
        LocalizedStringResource(stringLiteral: IslandDisplay(state: state, style: style).headline)
    }

    private static func alertBody(for state: CheckActivityAttributes.ContentState, style: IslandStyle) -> LocalizedStringResource {
        LocalizedStringResource(stringLiteral: IslandDisplay(state: state, style: style).footnote)
    }
}
