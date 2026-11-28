import ActivityKit
import Foundation
import SwiftUI
import UIKit
import UserNotifications

/// Live status of one thing the app needs.
enum PermissionStatus: Equatable {
    /// Allowed / working.
    case on
    /// Turned off: counts toward "needs attention".
    case off
    /// Not asked yet or can't be known yet.
    case pending
    /// Not blocking, but can slow things down (Low Power Mode).
    case warning

    var color: Color {
        switch self {
        case .on: Palette.signal
        case .off: Palette.alarm
        case .pending: Palette.textSecondary
        case .warning: Palette.caution
        }
    }

    var symbol: String {
        switch self {
        case .on: "checkmark.circle.fill"
        case .off: "exclamationmark.triangle.fill"
        case .pending: "circle.dashed"
        case .warning: "exclamationmark.circle.fill"
        }
    }
}

enum PermissionKind: String, CaseIterable, Identifiable {
    case notifications, timeSensitive, liveActivities, backgroundRefresh, trigger, lowPower
    var id: String { rawValue }
}

struct PermissionRow: Identifiable {
    let kind: PermissionKind
    let symbol: String
    let title: String
    let detail: String
    let status: PermissionStatus
    /// nil when there's nothing to fix.
    let fixTitle: String?

    var id: PermissionKind { kind }
}

/// Tracks every permission and setting the Action Button flow depends on, and requests the ones iOS lets apps ask for.
@Observable
final class PermissionCenter {
    var notificationStatus: UNAuthorizationStatus = .notDetermined
    var timeSensitive: UNNotificationSetting = .notSupported
    var liveActivitiesEnabled: Bool = true
    var backgroundRefresh: UIBackgroundRefreshStatus = .available
    var lowPowerMode: Bool = false
    var lastPress: Date?
    let hasActionButton: Bool = DeviceInfo.hasActionButton

    private static let registeredActivitiesKey = "permissions.liveActivitiesRegistered"

    init() {
        NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled }
        }
    }

    /// Re-reads everything. Called on every launch and every return to the app.
    func refresh() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationStatus = settings.authorizationStatus
        timeSensitive = settings.timeSensitiveSetting
        liveActivitiesEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
        backgroundRefresh = UIApplication.shared.backgroundRefreshStatus
        lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        lastPress = SetupState.lastShortcutRunAt
    }

    var notificationsAllowed: Bool {
        [.authorized, .provisional, .ephemeral].contains(notificationStatus)
    }

    // MARK: Requests

    /// Shows iOS's notification prompt (Time Sensitive comes with the entitlement). Returns whether allowed.
    @discardableResult
    func requestNotifications() async -> Bool {
        guard notificationStatus == .notDetermined else { return notificationsAllowed }
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        await refresh()
        return granted
    }

    var hasRegisteredLiveActivities: Bool {
        UserDefaults.standard.bool(forKey: Self.registeredActivitiesKey)
    }

    /// Starts a short-lived activity once so iOS offers its Live Activities choice early, not on the first real press.
    func registerLiveActivities() async {
        guard !hasRegisteredLiveActivities else { return }
        UserDefaults.standard.set(true, forKey: Self.registeredActivitiesKey)
        let start = await LiveActivityController.start()
        if start.activity != nil {
            try? await Task.sleep(for: .milliseconds(1500))
            await LiveActivityController.endAll()
        }
        await refresh()
    }

    // MARK: Rows

    var rows: [PermissionRow] {
        [notificationsRow, timeSensitiveRow, liveActivitiesRow, backgroundRefreshRow, triggerRow, lowPowerRow]
    }

    /// Items that are switched off. Pending and warnings don't count.
    var attentionCount: Int { rows.filter { $0.status == .off }.count }

    private var notificationsRow: PermissionRow {
        let status: PermissionStatus = notificationsAllowed ? .on : notificationStatus == .denied ? .off : .pending
        return PermissionRow(
            kind: .notifications, symbol: "bell.badge.fill", title: "Notifications",
            detail: "Backup alert when iOS blocks the Island",
            status: status,
            fixTitle: status == .on ? nil : status == .pending ? "Allow" : "Fix"
        )
    }

    private var timeSensitiveRow: PermissionRow {
        let status: PermissionStatus
        switch timeSensitive {
        case .enabled: status = .on
        case .disabled: status = notificationsAllowed ? .off : .pending
        default: status = .pending
        }
        return PermissionRow(
            kind: .timeSensitive, symbol: "clock.badge.exclamationmark.fill", title: "Time Sensitive",
            detail: "Lets the backup alert through Focus modes",
            status: status, fixTitle: status == .off ? "Fix" : nil
        )
    }

    private var liveActivitiesRow: PermissionRow {
        PermissionRow(
            kind: .liveActivities, symbol: "platter.filled.top.iphone", title: "Live Activities",
            detail: "Shows verdicts in the Dynamic Island",
            status: liveActivitiesEnabled ? .on : .off, fixTitle: liveActivitiesEnabled ? nil : "Fix"
        )
    }

    private var backgroundRefreshRow: PermissionRow {
        let status: PermissionStatus = backgroundRefresh == .available ? .on : .off
        return PermissionRow(
            kind: .backgroundRefresh, symbol: "arrow.triangle.2.circlepath", title: "Background App Refresh",
            detail: backgroundRefresh == .restricted ? "Restricted on this iPhone" : "Keeps History and widgets fresh",
            status: status, fixTitle: status == .off ? "Fix" : nil
        )
    }

    private var triggerRow: PermissionRow {
        let pressed = lastPress != nil
        return PermissionRow(
            kind: .trigger,
            symbol: hasActionButton ? "button.vertical.left.press.fill" : "hand.tap.fill",
            title: hasActionButton ? "Action Button" : "Back Tap",
            detail: pressed
                ? "Last press \(lastPress!.formatted(.relative(presentation: .named)))"
                : "Assign \"\(SetupState.shortcutName)\"",
            status: pressed ? .on : .pending,
            fixTitle: pressed ? nil : "Open"
        )
    }

    private var lowPowerRow: PermissionRow {
        PermissionRow(
            kind: .lowPower, symbol: lowPowerMode ? "battery.25percent" : "battery.100percent", title: "Low Power Mode",
            detail: lowPowerMode ? "On. Can delay the Island" : "Off",
            status: lowPowerMode ? .warning : .on, fixTitle: lowPowerMode ? "Settings" : nil
        )
    }

    // MARK: Fix

    func fix(_ kind: PermissionKind) {
        switch kind {
        case .notifications:
            if notificationStatus == .notDetermined {
                Task { await requestNotifications() }
            } else {
                SystemSettings.openNotificationSettings()
            }
        case .timeSensitive: SystemSettings.openNotificationSettings()
        case .liveActivities, .backgroundRefresh: SystemSettings.openAppSettings()
        case .trigger: hasActionButton ? SystemSettings.openActionButton() : SystemSettings.openBackTap()
        case .lowPower: SystemSettings.openBattery()
        }
    }
}
