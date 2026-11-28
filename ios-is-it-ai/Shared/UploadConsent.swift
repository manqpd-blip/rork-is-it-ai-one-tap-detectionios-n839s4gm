import Foundation

/// Whether the user allowed checks to send images to the detector. Shared through the App Group
/// so the app, the share extension and the shortcut intent all see the same answer.
/// App Review (5.1.1) requires consent naming the recipient before any upload happens.
nonisolated enum UploadConsent {
    private static let acceptedKey = "uploadConsentAccepted"
    private static let acceptedAtKey = "uploadConsentAcceptedAt"

    private static var defaults: UserDefaults? { UserDefaults(suiteName: HistoryRepository.appGroup) }

    static var accepted: Bool { defaults?.bool(forKey: acceptedKey) ?? false }

    static var acceptedAt: Date? { defaults?.object(forKey: acceptedAtKey) as? Date }

    static func accept() {
        defaults?.set(true, forKey: acceptedKey)
        defaults?.set(Date(), forKey: acceptedAtKey)
    }
}
