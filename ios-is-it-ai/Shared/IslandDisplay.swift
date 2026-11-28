import SwiftUI

/// Everything a Live Activity surface needs to draw one moment of a check, resolved for a style.
nonisolated struct IslandDisplay {
    let isChecking: Bool
    let isFailed: Bool
    let verdict: Verdict?
    let color: Color
    let symbol: String
    let word: String
    /// Plain label ("REAL", "AI"…), used where the chosen wording is emoji-only.
    let label: String
    let kicker: String
    let compact: String
    let stamp: String?
    let emoji: String
    let footnote: String
    let toolText: String?
    let headline: String
    let ringProgress: Double
    let showsPercentChip: Bool
}

extension IslandDisplay {
    nonisolated init(state: CheckActivityAttributes.ContentState, style: IslandStyle) {
        switch state.phase {
        case .checking:
            self.init(
                isChecking: true, isFailed: false, verdict: nil, color: Palette.text, symbol: "eye.fill",
                word: "Checking…", label: "CHECKING", kicker: "SCANNING", compact: "Checking", stamp: nil,
                emoji: "👀", footnote: "Hold tight — verdict in a second", toolText: nil, headline: "Checking…",
                ringProgress: 0, showsPercentChip: false
            )
        case .failed:
            let isEmoji = style.wording == .emoji
            self.init(
                isChecking: false, isFailed: true, verdict: nil, color: style.theme.failColor,
                symbol: "exclamationmark.triangle.fill", word: isEmoji ? "⚠️" : "TRY AGAIN", label: "ERROR",
                kicker: isEmoji ? "" : "NO VERDICT", compact: isEmoji ? "⚠️" : "Retry", stamp: nil, emoji: "⚠️",
                footnote: state.message ?? "Couldn't reach the detector.", toolText: nil, headline: "Couldn't check",
                ringProgress: 0, showsPercentChip: false
            )
        case .done:
            let verdict = state.verdict ?? .real
            // The confidence baked into the state carries the real percentage when that setting is on.
            let percent = min(100, max(0, Int((state.confidence * 100).rounded())))
            let tool: String? = (style.showTool && verdict == .ai) ? state.likelyTool.map { "Likely \($0)" } : nil
            let footnote: String
            switch verdict {
            case .real: footnote = "No signs of AI"
            case .ai: footnote = tool ?? "AI-generated image"
            case .deepfake: footnote = "Face-swap detected"
            case .unclear: footnote = "Not sure about this one — try again"
            }
            self.init(
                isChecking: false, isFailed: false, verdict: verdict, color: style.color(for: verdict),
                symbol: verdict.symbol, word: style.word(for: verdict), label: verdict.shortLabel.uppercased(),
                kicker: style.kicker(for: verdict, percent: percent), compact: style.compact(for: verdict, percent: percent),
                stamp: style.stamp(for: verdict),
                emoji: style.emoji(for: verdict), footnote: footnote, toolText: tool,
                headline: style.headline(for: verdict, percent: percent),
                ringProgress: state.confidence > 0 ? state.confidence : verdict.ringProgress,
                showsPercentChip: style.wording == .percent && verdict != .unclear
            )
        }
    }
}
