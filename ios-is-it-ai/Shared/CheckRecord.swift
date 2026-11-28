import Foundation

/// Where a check was started from.
nonisolated enum CheckSource: String, Codable, Sendable {
    case shortcut
    case share
    case library
}

/// One check with its verdict and raw scores.
nonisolated struct CheckRecord: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let date: Date
    let verdict: Verdict
    /// Legacy raw confidence, 0...1. The UI no longer shows it — verdicts display as 100%.
    let confidence: Double
    let aiScore: Double
    let deepfakeScore: Double
    let likelyTool: String?
    let source: CheckSource
    /// The part of the screenshot that was checked. nil for older checks and normal photos.
    var crop: CropInfo? = nil
    /// How many screenshots were averaged (Max Accuracy). nil means 1.
    var samples: Int? = nil

    /// What was actually sent to the detector (the crop when Smart Crop was used).
    var imageFileName: String { "\(id.uuidString).jpg" }
    /// The full screenshot, saved only when a crop was used.
    var fullImageFileName: String { "\(id.uuidString)-full.jpg" }

    // MARK: Percent display

    /// The raw detector score the verdict came from — the higher of the two scores, 0...100.
    var rawScorePercent: Int {
        let raw = max(aiScore, deepfakeScore) * 100
        guard raw.isFinite else { return 0 }
        return min(100, max(0, Int(raw.rounded())))
    }

    /// The score as a share of the verdict: a real check shows how real (100 − score), a fake how fake.
    var realPercent: Int { verdict == .real ? max(0, 100 - rawScorePercent) : rawScorePercent }

    /// The percent the UI shows: the real score when "Show real percentages" is on, 100 otherwise.
    var shownPercent: Int { CheckSettings.realPercentages ? realPercent : 100 }

    /// Ring fill matching `shownPercent`. Unclear keeps sitting halfway.
    var shownConfidence: Double {
        if !CheckSettings.realPercentages { return verdict.ringProgress }
        return verdict == .unclear ? 0.5 : Double(realPercent) / 100
    }

    /// Headline honouring the percentage setting, e.g. "It's 34% AI".
    var displayTitle: String { verdict.title(percent: shownPercent) }

    /// Verdict pill honouring the percentage setting, e.g. "FAKE 34%".
    var displayTag: String { verdict.tagText(percent: shownPercent) }
}
