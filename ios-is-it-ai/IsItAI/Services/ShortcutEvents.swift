import Foundation

/// Bridges results from the Shortcuts action to the app's UI when the app is running,
/// so a check fired while the app is open (where iOS hides our own Island) still shows up.
enum ShortcutEvents {
    static var handler: ((VerdictBanner.Kind) -> Void)?

    static func publish(_ kind: VerdictBanner.Kind) {
        handler?(kind)
    }
}
