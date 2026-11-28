import SwiftUI

/// The possible outcomes of a check.
nonisolated enum Verdict: String, Codable, Hashable, CaseIterable, Sendable {
    case real
    case ai
    case deepfake
    /// Score landed in the 7–10% grey zone. Never saved to history.
    case unclear

    var isFake: Bool { self == .ai || self == .deepfake }

    /// Full sentence used in headlines, with the percent baked in.
    func title(percent: Int) -> String {
        switch self {
        case .real: "It's \(percent)% Real"
        case .ai: "It's \(percent)% AI"
        case .deepfake: "It's \(percent)% Deepfake"
        case .unclear: "Unclear — try again"
        }
    }

    var title: String { title(percent: 100) }

    /// Small kicker shown above the big word.
    func kicker(percent: Int) -> String {
        self == .unclear ? "NOT SURE" : "IT'S \(percent)%"
    }

    var kicker: String { kicker(percent: 100) }

    /// Big bold word used in the Dynamic Island.
    var word: String {
        switch self {
        case .real: "REAL"
        case .ai: "AI"
        case .deepfake: "DEEPFAKE"
        case .unclear: "UNCLEAR"
        }
    }

    /// Rubber-stamp text.
    var stamp: String {
        switch self {
        case .real: "REAL"
        case .ai, .deepfake: "FAKE"
        case .unclear: "UNSURE"
        }
    }

    /// Short filter label.
    var shortLabel: String {
        switch self {
        case .real: "Real"
        case .ai: "AI"
        case .deepfake: "Deepfake"
        case .unclear: "Unclear"
        }
    }

    /// Compact pill text, e.g. "FAKE 100%".
    func tagText(percent: Int) -> String {
        self == .unclear ? "UNSURE" : "\(stamp) \(percent)%"
    }

    var tagText: String { tagText(percent: 100) }

    /// How full the ring is drawn: verdicts are always 100%, unclear sits halfway.
    var ringProgress: Double {
        self == .unclear ? 0.5 : 1
    }

    var color: Color {
        switch self {
        case .real: Palette.signal
        case .ai, .deepfake: Palette.alarm
        case .unclear: Palette.caution
        }
    }

    var symbol: String {
        switch self {
        case .real: "checkmark.seal.fill"
        case .ai: "sparkles"
        case .deepfake: "theatermasks.fill"
        case .unclear: "questionmark"
        }
    }
}
