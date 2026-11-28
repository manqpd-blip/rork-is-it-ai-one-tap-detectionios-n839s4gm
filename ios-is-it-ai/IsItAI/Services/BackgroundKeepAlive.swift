import UIKit

/// Asks iOS for a little extra background time so a verdict can be delivered and linger
/// after the shortcut that started it has already finished.
final class BackgroundKeepAlive {
    private var identifier: UIBackgroundTaskIdentifier = .invalid

    init(name: String) {
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            self?.finish()
        }
    }

    func finish() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
