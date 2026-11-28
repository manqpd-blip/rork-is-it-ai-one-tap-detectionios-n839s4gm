import Foundation
import UserNotifications

/// Backup alert: when iOS blocks the Dynamic Island, the verdict arrives as a Time Sensitive notification.
nonisolated enum VerdictNotifier {
    /// Posts the verdict right away. Returns whether iOS accepted it.
    @discardableResult
    static func send(_ state: CheckActivityAttributes.ContentState, style: IslandStyle = IslandStyleStore.load()) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
                || settings.authorizationStatus == .ephemeral else { return false }

        let display = IslandDisplay(state: state, style: style)
        let content = UNMutableNotificationContent()
        content.title = display.headline
        content.body = display.footnote
        content.sound = style.alertSound ? .default : nil
        content.interruptionLevel = .timeSensitive
        content.relevanceScore = 1
        content.threadIdentifier = "verdict"

        let request = UNNotificationRequest(identifier: "verdict-\(UUID().uuidString)", content: content, trigger: nil)
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }
}
