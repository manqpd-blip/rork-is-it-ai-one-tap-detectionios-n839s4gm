import UIKit

/// Verdict haptics: soft double tap for Real, sharp triple buzz for fakes, one gentle buzz for Unclear.
/// Scaled by the strength chosen in Advanced Settings.
enum Haptics {
    static func verdict(_ verdict: Verdict, strength: HapticStrength = IslandStyleStore.load().haptics) {
        let scale = strength.scale
        guard scale > 0 else { return }
        switch verdict {
        case .ai, .deepfake:
            pulse(style: .rigid, count: 3, gap: 0.11, intensity: 1 * scale)
        case .real:
            pulse(style: .soft, count: 2, gap: 0.16, intensity: 0.8 * scale)
        case .unclear:
            pulse(style: .soft, count: 1, gap: 0, intensity: 0.6 * scale)
        }
    }

    static func failure(strength: HapticStrength = IslandStyleStore.load().haptics) {
        guard strength != .off else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private static func pulse(style: UIImpactFeedbackGenerator.FeedbackStyle, count: Int, gap: Double, intensity: CGFloat) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        for index in 0..<count {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * gap) {
                generator.impactOccurred(intensity: intensity)
            }
        }
    }
}
