import UIKit

/// Jumps into the Settings app.
enum SystemSettings {
    /// Lands directly on Settings → Action Button, falling back to the main Settings page.
    /// The identifier is all caps — mixed case ("ActionButton") silently lands on the wrong page.
    static func openActionButton() {
        open(candidates: ["prefs:root=ACTION_BUTTON", "App-prefs:root=ACTION_BUTTON", "App-prefs:"])
    }

    /// Settings → Accessibility → Touch → Back Tap (as deep as iOS allows), falling back to Settings.
    static func openBackTap() {
        open(candidates: [
            "prefs:root=ACCESSIBILITY&path=TOUCH_REACHABILITY_TITLE",
            "App-prefs:root=ACCESSIBILITY&path=TOUCH_REACHABILITY_TITLE",
            "App-prefs:root=ACCESSIBILITY",
            "App-prefs:"
        ])
    }

    /// Settings → Battery (Low Power Mode).
    static func openBattery() {
        open(candidates: ["prefs:root=BATTERY_USAGE", "App-prefs:root=BATTERY_USAGE", "App-prefs:"])
    }

    /// This app's notification settings (Time Sensitive lives here).
    static func openNotificationSettings() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else {
            openAppSettings()
            return
        }
        UIApplication.shared.open(url) { success in
            if !success { openAppSettings() }
        }
    }

    /// This app's page in Settings (Live Activities, Background App Refresh…).
    static func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private static func open(candidates: [String]) {
        guard let first = candidates.first, let url = URL(string: first) else {
            openAppSettings()
            return
        }
        UIApplication.shared.open(url) { success in
            if success { return }
            if candidates.count > 1 {
                open(candidates: Array(candidates.dropFirst()))
            } else {
                // Apple blocks the private prefs schemes on most iOS versions. The app's own
                // Settings page is the one officially supported route — land there so the
                // user is never left with a button that silently does nothing.
                openAppSettings()
            }
        }
    }
}
