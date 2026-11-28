import SwiftUI

/// Circular confidence ring with a soft glow. Animates when `progress` changes inside an animation.
struct ConfidenceRingView<Center: View>: View {
    let progress: Double
    let color: Color
    let lineWidth: CGFloat
    let center: Center

    init(progress: Double, color: Color, lineWidth: CGFloat = 6, @ViewBuilder center: () -> Center) {
        self.progress = progress
        self.color = color
        self.lineWidth = lineWidth
        self.center = center()
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.55), radius: lineWidth * 0.9)
            center
        }
        .padding(lineWidth / 2)
    }
}

/// Tilted rubber-stamp badge that says REAL or FAKE.
struct VerdictStampView: View {
    let text: String
    let color: Color
    let fontSize: CGFloat

    var body: some View {
        Text(text)
            .font(.system(size: fontSize, weight: .black))
            .kerning(fontSize * 0.14)
            .foregroundStyle(color)
            .padding(.leading, fontSize * 0.5)
            .padding(.trailing, fontSize * 0.36)
            .padding(.vertical, fontSize * 0.16)
            .overlay {
                RoundedRectangle(cornerRadius: fontSize * 0.2)
                    .strokeBorder(color, lineWidth: max(1.5, fontSize * 0.1))
            }
            .overlay {
                RoundedRectangle(cornerRadius: fontSize * 0.12)
                    .strokeBorder(color.opacity(0.55), lineWidth: max(0.75, fontSize * 0.035))
                    .padding(fontSize * 0.16)
            }
            .rotationEffect(.degrees(-12))
            .fixedSize()
    }
}
