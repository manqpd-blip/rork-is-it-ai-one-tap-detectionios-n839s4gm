import Foundation

/// Milliseconds elapsed since `start`.
nonisolated func elapsedMs(since start: ContinuousClock.Instant) -> Int {
    let duration = ContinuousClock.now - start
    let parts = duration.components
    return Int(parts.seconds * 1000 + parts.attoseconds / 1_000_000_000_000_000)
}
