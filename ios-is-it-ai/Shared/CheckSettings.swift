import Foundation

/// Check options shared through the App Group, so the shortcut action and share extension follow them too.
nonisolated enum CheckSettings {
    private static let smartCropKey = "settings.smartCrop"
    private static let maxAccuracyKey = "settings.maxAccuracy"
    private static let realPercentagesKey = "settings.realPercentages"

    private static var defaults: UserDefaults? { UserDefaults(suiteName: HistoryRepository.appGroup) }

    /// Check only the photo or video frame on screen instead of the whole screenshot. On by default.
    static var smartCrop: Bool {
        get { defaults?.object(forKey: smartCropKey) as? Bool ?? true }
        set { defaults?.set(newValue, forKey: smartCropKey) }
    }

    /// Two screenshots per press, two detector calls, scores averaged. Off by default.
    static var maxAccuracy: Bool {
        get { defaults?.object(forKey: maxAccuracyKey) as? Bool ?? false }
        set { defaults?.set(newValue, forKey: maxAccuracyKey) }
    }

    /// Show the detector's actual score instead of a clean 100%. Off by default.
    static var realPercentages: Bool {
        get { defaults?.object(forKey: realPercentagesKey) as? Bool ?? false }
        set { defaults?.set(newValue, forKey: realPercentagesKey) }
    }
}
