import ActivityKit
import Foundation

/// Live Activity model for a single check: "Checking…" first, then the verdict.
nonisolated struct CheckActivityAttributes: ActivityAttributes {
    nonisolated enum Phase: String, Codable, Hashable, Sendable {
        case checking
        case done
        case failed
    }

    nonisolated struct ContentState: Codable, Hashable, Sendable {
        var phase: Phase
        var verdict: Verdict?
        var confidence: Double
        var likelyTool: String?
        var message: String?

        static let checking = ContentState(phase: .checking, verdict: nil, confidence: 0, likelyTool: nil, message: nil)

        static func done(_ record: CheckRecord) -> ContentState {
            ContentState(phase: .done, verdict: record.verdict, confidence: record.shownConfidence, likelyTool: record.likelyTool, message: nil)
        }

        static func sample(_ verdict: Verdict, tool: String?) -> ContentState {
            ContentState(phase: .done, verdict: verdict, confidence: verdict.ringProgress, likelyTool: tool, message: nil)
        }

        static func failed(_ message: String) -> ContentState {
            ContentState(phase: .failed, verdict: nil, confidence: 0, likelyTool: nil, message: message)
        }
    }

    let startedAt: Date
    /// The look chosen in Advanced Settings when this check started.
    let style: IslandStyle
}
