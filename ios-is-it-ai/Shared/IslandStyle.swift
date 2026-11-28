import SwiftUI

/// How the expanded Dynamic Island arranges a verdict.
nonisolated enum IslandLayout: String, Codable, CaseIterable, Identifiable, Sendable {
    case classic, minimal, giantWord, stamp, ticker, emoji

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: "Classic"
        case .minimal: "Minimal"
        case .giantWord: "Giant Word"
        case .stamp: "Stamp"
        case .ticker: "Ticker"
        case .emoji: "Emoji"
        }
    }

    var caption: String {
        switch self {
        case .classic: "Ring, word & stamp"
        case .minimal: "Icon + short word"
        case .giantWord: "Fills the Island"
        case .stamp: "Rubber-stamp slam"
        case .ticker: "Breaking-news strip"
        case .emoji: "One big symbol"
        }
    }
}

/// Color set used for verdicts.
nonisolated enum IslandTheme: String, Codable, CaseIterable, Identifiable, Sendable {
    case classic, highContrast, mono, colorblind

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: "Classic"
        case .highContrast: "High Contrast"
        case .mono: "Mono"
        case .colorblind: "Colorblind-Safe"
        }
    }

    func color(for verdict: Verdict) -> Color {
        switch (self, verdict) {
        case (.classic, _): verdict.color
        case (.highContrast, .real): Color(red: 0, green: 1, blue: 0.38)
        case (.highContrast, .ai), (.highContrast, .deepfake): Color(red: 1, green: 0.13, blue: 0.13)
        case (.highContrast, .unclear): Color(red: 1, green: 0.9, blue: 0)
        case (.mono, .unclear): Palette.textSecondary
        case (.mono, _): Palette.text
        case (.colorblind, .real): Color(red: 10 / 255, green: 132 / 255, blue: 1)
        case (.colorblind, .ai), (.colorblind, .deepfake): Color(red: 1, green: 159 / 255, blue: 10 / 255)
        case (.colorblind, .unclear): Palette.text
        }
    }

    var failColor: Color { Palette.textSecondary }

    var swatches: [Color] { [color(for: .real), color(for: .ai), color(for: .unclear)] }
}

/// What the verdict says.
nonisolated enum IslandWording: String, Codable, CaseIterable, Identifiable, Sendable {
    case percent, fakeReal, emoji, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .percent: "100% AI"
        case .fakeReal: "FAKE / REAL"
        case .emoji: "Emoji only"
        case .custom: "Custom"
        }
    }
}

nonisolated enum HapticStrength: String, Codable, CaseIterable, Identifiable, Sendable {
    case off, light, medium, strong

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: "Off"
        case .light: "Light"
        case .medium: "Medium"
        case .strong: "Strong"
        }
    }

    var scale: CGFloat {
        switch self {
        case .off: 0
        case .light: 0.45
        case .medium: 0.8
        case .strong: 1
        }
    }
}

/// What the Island shows while a check is running.
nonisolated enum CheckingAnimation: String, Codable, CaseIterable, Identifiable, Sendable {
    case ring, pulse, scan, countdown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ring: "Spinning Ring"
        case .pulse: "Pulsing Eye"
        case .scan: "Scan Line"
        case .countdown: "Countdown"
        }
    }
}

/// Every user-adjustable aspect of how a verdict is delivered in the Dynamic Island, Lock Screen and in-app banner.
nonisolated struct IslandStyle: Codable, Hashable, Sendable {
    static let customLimit = 16
    static let standard = IslandStyle()

    var layout: IslandLayout = .classic
    var theme: IslandTheme = .classic
    var wording: IslandWording = .percent
    var customReal: String = "LEGIT"
    var customAI: String = "BOT-MADE"
    var customDeepfake: String = "FACE SWAP"
    var customUnclear: String = "HMM…"
    var lingerSeconds: Double = 6
    var alertSound: Bool = true
    var haptics: HapticStrength = .medium
    var showTool: Bool = true
    var checking: CheckingAnimation = .ring

    enum CodingKeys: String, CodingKey {
        case layout, theme, wording, customReal, customAI, customDeepfake, customUnclear
        case lingerSeconds, alertSound, haptics, showTool, checking
    }

    init() {}

    /// Tolerant decoding so older saved styles keep working when new options are added.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = IslandStyle()
        layout = (try? c.decodeIfPresent(IslandLayout.self, forKey: .layout)) ?? d.layout
        theme = (try? c.decodeIfPresent(IslandTheme.self, forKey: .theme)) ?? d.theme
        wording = (try? c.decodeIfPresent(IslandWording.self, forKey: .wording)) ?? d.wording
        customReal = (try? c.decodeIfPresent(String.self, forKey: .customReal)) ?? d.customReal
        customAI = (try? c.decodeIfPresent(String.self, forKey: .customAI)) ?? d.customAI
        customDeepfake = (try? c.decodeIfPresent(String.self, forKey: .customDeepfake)) ?? d.customDeepfake
        customUnclear = (try? c.decodeIfPresent(String.self, forKey: .customUnclear)) ?? d.customUnclear
        lingerSeconds = (try? c.decodeIfPresent(Double.self, forKey: .lingerSeconds)) ?? d.lingerSeconds
        alertSound = (try? c.decodeIfPresent(Bool.self, forKey: .alertSound)) ?? d.alertSound
        haptics = (try? c.decodeIfPresent(HapticStrength.self, forKey: .haptics)) ?? d.haptics
        showTool = (try? c.decodeIfPresent(Bool.self, forKey: .showTool)) ?? d.showTool
        checking = (try? c.decodeIfPresent(CheckingAnimation.self, forKey: .checking)) ?? d.checking
    }

    /// Copy with one setting changed (used for option previews).
    func with<Value>(_ keyPath: WritableKeyPath<IslandStyle, Value>, _ value: Value) -> IslandStyle {
        var copy = self
        copy[keyPath: keyPath] = value
        return copy
    }

    func color(for verdict: Verdict) -> Color { theme.color(for: verdict) }

    func emoji(for verdict: Verdict) -> String {
        switch verdict {
        case .real: "✅"
        case .ai: "🤖"
        case .deepfake: "🎭"
        case .unclear: "🤔"
        }
    }

    func customText(for verdict: Verdict) -> String {
        let raw: String
        switch verdict {
        case .real: raw = customReal
        case .ai: raw = customAI
        case .deepfake: raw = customDeepfake
        case .unclear: raw = customUnclear
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? verdict.word : trimmed
    }

    /// The big word in the Island.
    func word(for verdict: Verdict) -> String {
        switch wording {
        case .percent: verdict.word
        case .fakeReal: verdict.stamp
        case .emoji: emoji(for: verdict)
        case .custom: customText(for: verdict)
        }
    }

    /// Small label above the word. Empty means hidden.
    func kicker(for verdict: Verdict, percent: Int = 100) -> String {
        switch wording {
        case .percent:
            return verdict.kicker(percent: percent)
        case .fakeReal:
            switch verdict {
            case .real: return "VERIFIED"
            case .ai: return "AI-GENERATED"
            case .deepfake: return "FACE SWAP"
            case .unclear: return "NOT SURE"
            }
        case .emoji:
            return ""
        case .custom:
            return verdict == .unclear ? "NOT SURE" : "VERDICT"
        }
    }

    /// Short text for the compact Island.
    func compact(for verdict: Verdict, percent: Int = 100) -> String {
        switch wording {
        case .percent: verdict.tagText(percent: percent)
        case .fakeReal: verdict.stamp
        case .emoji: emoji(for: verdict)
        case .custom: String(customText(for: verdict).prefix(10))
        }
    }

    func stamp(for verdict: Verdict) -> String {
        switch wording {
        case .percent, .fakeReal: verdict.stamp
        case .emoji: emoji(for: verdict)
        case .custom: String(customText(for: verdict).prefix(12))
        }
    }

    /// Full headline used for the alert title and the Lock Screen.
    func headline(for verdict: Verdict, percent: Int = 100) -> String {
        switch wording {
        case .percent:
            return verdict.title(percent: percent)
        case .fakeReal:
            return verdict == .unclear ? "Unsure — try again" : "It's \(verdict.stamp.capitalized)"
        case .emoji:
            return "\(emoji(for: verdict)) \(verdict.shortLabel)"
        case .custom:
            return customText(for: verdict)
        }
    }

    /// One-line summary for debug reports.
    var summary: String {
        "layout=\(layout.rawValue) theme=\(theme.rawValue) wording=\(wording.rawValue) linger=\(Int(lingerSeconds))s sound=\(alertSound ? "on" : "off") haptics=\(haptics.rawValue) tool=\(showTool ? "shown" : "hidden") checking=\(checking.rawValue)"
    }
}

/// Persists the style in the App Group so the shortcut action and share extension use it too.
nonisolated enum IslandStyleStore {
    private static let key = "islandStyle.v1"

    private static var defaults: UserDefaults? { UserDefaults(suiteName: HistoryRepository.appGroup) }

    static func load() -> IslandStyle {
        guard let data = defaults?.data(forKey: key),
              let style = try? JSONDecoder().decode(IslandStyle.self, from: data) else { return .standard }
        return style
    }

    static func save(_ style: IslandStyle) {
        guard let data = try? JSONEncoder().encode(style) else { return }
        defaults?.set(data, forKey: key)
    }
}
