import Foundation

/// Small flags shared through the App Group.
nonisolated enum SetupState {
    private static let shortcutUsedKey = "shortcutUsed"
    private static let lastRunKey = "shortcutLastRunAt"
    private static let versionKey = "shortcutVersion"

    /// Version of the shortcut behind `shortcutICloudLink`. 2 = takes two screenshots (Max Accuracy ready).
    static let latestShortcutLinkVersion = 2

    /// Name of the ready-made shortcut as it appears in the Shortcuts app.
    /// Must match the name the iCloud link installs under exactly — the practice run targets it by name.
    static let shortcutName = "Check Screen For AI x1"

    /// The ready-made shortcut on iCloud — opens straight into Shortcuts' Add screen.
    static let shortcutICloudLink: URL? = URL(string: "https://www.icloud.com/shortcuts/d453150229404be1a43054b5d332a27f")

    /// Whether there's a one-tap Add Shortcut link, or the shortcut has to be built by hand.
    static var hasReadyMadeLink: Bool { shortcutICloudLink != nil }

    /// Opens a blank new shortcut in the Shortcuts app.
    static let createShortcutURL = URL(string: "shortcuts://create-shortcut")

    /// Steps to build the shortcut by hand.
    static let buildRecipe: [String] = [
        "Name the new shortcut \"\(shortcutName)\"",
        "Add Take Screenshot, then a second Take Screenshot",
        "Add Check Screenshot (from Is it AI?)",
        "Tap its arrow: Screenshot = first, Second Screenshot = second"
    ]

    /// Runs the installed shortcut once (used for the practice run that answers every permission prompt).
    static var runShortcutURL: URL? {
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "run-shortcut"
        components.queryItems = [URLQueryItem(name: "name", value: shortcutName)]
        return components.url
    }

    /// Signed copy of the same shortcut bundled inside the app, used as an offline fallback.
    static var bundledShortcutFile: URL? {
        Bundle.main.url(forResource: shortcutName, withExtension: "shortcut")
    }

    private static var defaults: UserDefaults? { UserDefaults(suiteName: HistoryRepository.appGroup) }

    static var hasUsedShortcut: Bool { defaults?.bool(forKey: shortcutUsedKey) ?? false }

    static var lastShortcutRunAt: Date? { defaults?.object(forKey: lastRunKey) as? Date }

    /// 1 = the original one-screenshot shortcut, 2 = the two-screenshot shortcut. nil until the first press.
    static var lastShortcutVersion: Int? {
        let value = defaults?.integer(forKey: versionKey) ?? 0
        return value == 0 ? nil : value
    }

    /// The old shortcut still works, but Max Accuracy needs the second screenshot only the new one sends.
    static var shouldUpdateShortcut: Bool {
        guard hasUsedShortcut, (lastShortcutVersion ?? 1) < 2 else { return false }
        return CheckSettings.maxAccuracy || latestShortcutLinkVersion >= 2
    }

    static func markShortcutUsed(version: Int = 1) {
        defaults?.set(true, forKey: shortcutUsedKey)
        defaults?.set(Date(), forKey: lastRunKey)
        defaults?.set(version, forKey: versionKey)
    }
}
