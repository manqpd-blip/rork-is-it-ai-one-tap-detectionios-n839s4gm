import SwiftUI

/// Regions of the Dynamic Island a check renders into.
enum IslandRegion {
    case leading, center, trailing, bottom, compactLeading, compactTrailing, minimal
}

/// Renders one region of the check Live Activity for the chosen style.
/// Shared by the widget's real Dynamic Island and the app's previews and banner, so they always match.
struct IslandRegionView: View {
    let region: IslandRegion
    let state: CheckActivityAttributes.ContentState
    let style: IslandStyle
    let startedAt: Date
    /// App previews can run continuous animations; Live Activities can't.
    var isAnimated: Bool = false

    var body: some View {
        let display = IslandDisplay(state: state, style: style)
        switch region {
        case .leading: leading(display)
        case .center: center(display)
        case .trailing: trailing(display)
        case .bottom: bottom(display)
        case .compactLeading, .minimal: compactLeading(display)
        case .compactTrailing: compactTrailing(display)
        }
    }

    @ViewBuilder
    private func leading(_ d: IslandDisplay) -> some View {
        if d.isChecking {
            CheckingIndicator(animation: style.checking, startedAt: startedAt, size: 52, lineWidth: 5)
                .padding(.leading, 4)
                .padding(.top, 4)
        } else {
            switch style.layout {
            case .classic:
                VerdictRing(display: d, size: 52, lineWidth: 5)
                    .padding(.leading, 4)
                    .padding(.top, 4)
            case .minimal:
                Image(systemName: d.symbol)
                    .font(.system(size: 28, weight: .black))
                    .foregroundStyle(d.color)
                    .padding(.leading, 6)
                    .padding(.top, 6)
            case .ticker:
                Image(systemName: d.symbol)
                    .font(.system(size: 20, weight: .black))
                    .foregroundStyle(d.color)
                    .padding(.leading, 6)
                    .padding(.top, 8)
            case .giantWord, .stamp, .emoji:
                EmptyView()
            }
        }
    }

    @ViewBuilder
    private func center(_ d: IslandDisplay) -> some View {
        if d.isChecking {
            VStack(spacing: 1) {
                KickerText(text: "SCANNING")
                Text("Checking…")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(Palette.text)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 6)
        } else {
            switch style.layout {
            case .classic:
                VStack(spacing: 1) {
                    if !d.kicker.isEmpty { KickerText(text: d.kicker) }
                    Text(d.word)
                        .font(.system(size: 30, weight: .black))
                        .foregroundStyle(d.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
            case .minimal:
                Text(d.word)
                    .font(.system(size: 24, weight: .black))
                    .foregroundStyle(d.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
            case .giantWord:
                if !d.kicker.isEmpty {
                    KickerText(text: d.kicker)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 6)
                }
            case .stamp:
                Group {
                    if let stamp = d.stamp {
                        VerdictStampView(text: stamp, color: d.color, fontSize: 24)
                    } else {
                        Text(d.word)
                            .font(.system(size: 26, weight: .black))
                            .foregroundStyle(d.color)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
            case .ticker:
                VStack(spacing: 1) {
                    KickerText(text: "● LIVE VERDICT", color: d.color)
                    Text(d.kicker.isEmpty ? d.label : d.kicker)
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
            case .emoji:
                Text(d.emoji)
                    .font(.system(size: 46))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 2)
            }
        }
    }

    @ViewBuilder
    private func trailing(_ d: IslandDisplay) -> some View {
        if !d.isChecking {
            switch style.layout {
            case .classic:
                if let stamp = d.stamp {
                    VerdictStampView(text: stamp, color: d.color, fontSize: 15)
                        .padding(.trailing, 6)
                        .padding(.top, 14)
                }
            case .ticker:
                Text(d.compact)
                    .font(.system(size: 13, weight: .heavy).monospacedDigit())
                    .foregroundStyle(d.color)
                    .lineLimit(1)
                    .padding(.trailing, 6)
                    .padding(.top, 10)
            case .minimal, .giantWord, .stamp, .emoji:
                EmptyView()
            }
        }
    }

    @ViewBuilder
    private func bottom(_ d: IslandDisplay) -> some View {
        if d.isChecking {
            if style.checking == .scan {
                ScanBar(startedAt: startedAt)
                    .padding(.horizontal, 6)
            } else {
                FootnoteText(text: d.footnote)
                    .padding(.horizontal, 6)
            }
        } else {
            switch style.layout {
            case .classic:
                ClassicFooter(display: d)
                    .padding(.horizontal, 6)
            case .minimal:
                EmptyView()
            case .giantWord:
                VStack(spacing: 0) {
                    Text(d.word)
                        .font(.system(size: 58, weight: .black))
                        .foregroundStyle(d.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.3)
                        .frame(maxWidth: .infinity)
                    FootnoteText(text: d.footnote, isCentered: true)
                }
            case .stamp:
                FootnoteText(text: d.footnote, isCentered: true)
                    .padding(.top, 4)
            case .ticker:
                TickerStrip(display: d, isAnimated: isAnimated)
                    .padding(.horizontal, 4)
            case .emoji:
                VStack(spacing: 2) {
                    Text(style.wording == .emoji ? d.label : d.word)
                        .font(.system(size: 18, weight: .black))
                        .foregroundStyle(d.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    FootnoteText(text: d.footnote, isCentered: true)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private func compactLeading(_ d: IslandDisplay) -> some View {
        if d.isChecking {
            CheckingIndicator(animation: style.checking, startedAt: startedAt, size: 20, lineWidth: 2.5)
        } else if style.layout == .emoji || style.wording == .emoji {
            Text(d.emoji)
                .font(.system(size: 15))
        } else if style.layout == .classic {
            VerdictRing(display: d, size: 20, lineWidth: 2.5)
        } else {
            Image(systemName: d.symbol)
                .font(.system(size: 14, weight: .black))
                .foregroundStyle(d.color)
        }
    }

    @ViewBuilder
    private func compactTrailing(_ d: IslandDisplay) -> some View {
        if d.isChecking {
            if style.checking == .countdown {
                Text(timerInterval: startedAt...startedAt.addingTimeInterval(10), countsDown: true)
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 36)
            } else {
                Text("Checking")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
            }
        } else {
            Text(d.compact)
                .font(.system(size: 13, weight: .heavy).monospacedDigit())
                .foregroundStyle(d.color)
                .lineLimit(1)
        }
    }
}

/// Lock Screen card (also the banner on iPhones without a Dynamic Island).
struct IslandLockScreenView: View {
    let state: CheckActivityAttributes.ContentState
    let style: IslandStyle
    let startedAt: Date
    var isAnimated: Bool = false

    var body: some View {
        let d = IslandDisplay(state: state, style: style)
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                leadingVisual(d)
                    .frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title(d))
                        .font(.system(size: style.layout == .giantWord && !d.isChecking ? 34 : 22, weight: .black))
                        .foregroundStyle(d.isChecking ? Palette.text : d.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    if d.isChecking && style.checking == .scan {
                        ScanBar(startedAt: startedAt)
                    } else {
                        Text(d.footnote)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.textSecondary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                if !d.isChecking, style.layout == .classic || style.layout == .stamp, let stamp = d.stamp {
                    VerdictStampView(text: stamp, color: d.color, fontSize: style.layout == .stamp ? 20 : 16)
                }
            }
            if !d.isChecking, style.layout == .ticker {
                TickerStrip(display: d, isAnimated: isAnimated)
            }
        }
        .padding(16)
    }

    private func title(_ d: IslandDisplay) -> String {
        if d.isChecking { return "Checking…" }
        switch style.layout {
        case .giantWord, .minimal: return d.word
        case .emoji: return style.wording == .emoji ? d.label.capitalized : d.word
        case .classic, .stamp, .ticker: return d.headline
        }
    }

    @ViewBuilder
    private func leadingVisual(_ d: IslandDisplay) -> some View {
        if d.isChecking {
            CheckingIndicator(animation: style.checking, startedAt: startedAt, size: 54, lineWidth: 5)
        } else if style.layout == .emoji || style.wording == .emoji {
            Text(d.emoji).font(.system(size: 38))
        } else if style.layout == .minimal || style.layout == .ticker {
            Image(systemName: d.symbol)
                .font(.system(size: 28, weight: .black))
                .foregroundStyle(d.color)
        } else {
            VerdictRing(display: d, size: 54, lineWidth: 5)
        }
    }
}

/// What spins while a check runs.
struct CheckingIndicator: View {
    let animation: CheckingAnimation
    let startedAt: Date
    let size: CGFloat
    let lineWidth: CGFloat

    var body: some View {
        Group {
            switch animation {
            case .ring:
                ProgressView(timerInterval: startedAt...startedAt.addingTimeInterval(8), countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.circular)
                .tint(Palette.text)
                .overlay {
                    Image(systemName: "eye.fill")
                        .font(.system(size: size * 0.36, weight: .bold))
                }
            case .pulse:
                ZStack {
                    Circle()
                        .stroke(Palette.text.opacity(0.25), lineWidth: lineWidth)
                    Image(systemName: "eye.fill")
                        .font(.system(size: size * 0.42, weight: .bold))
                        .symbolEffect(.pulse, options: .repeating)
                }
            case .scan:
                Image(systemName: "viewfinder")
                    .font(.system(size: size * 0.7, weight: .semibold))
                    .overlay {
                        Image(systemName: "eye.fill")
                            .font(.system(size: size * 0.24, weight: .bold))
                    }
            case .countdown:
                if size < 30 {
                    Image(systemName: "timer")
                        .font(.system(size: size * 0.7, weight: .bold))
                } else {
                    ZStack {
                        Circle()
                            .stroke(Palette.text.opacity(0.25), lineWidth: lineWidth)
                        Text(timerInterval: startedAt...startedAt.addingTimeInterval(10), countsDown: true)
                            .font(.system(size: size * 0.24, weight: .heavy).monospacedDigit())
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, size * 0.12)
                    }
                }
            }
        }
        .foregroundStyle(Palette.text)
        .frame(width: size, height: size)
    }
}

/// Verdict ring, or a warning glyph for errors.
struct VerdictRing: View {
    let display: IslandDisplay
    let size: CGFloat
    let lineWidth: CGFloat

    var body: some View {
        Group {
            if display.isFailed {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: size * 0.5, weight: .bold))
                    .foregroundStyle(display.color)
            } else {
                ConfidenceRingView(progress: display.ringProgress, color: display.color, lineWidth: lineWidth) {
                    Image(systemName: display.symbol)
                        .font(.system(size: size * 0.34, weight: .black))
                        .foregroundStyle(display.color)
                }
            }
        }
        .frame(width: size, height: size)
    }
}

/// A horizontal sweep that fills while the detector works.
struct ScanBar: View {
    let startedAt: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ProgressView(timerInterval: startedAt...startedAt.addingTimeInterval(6), countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.linear)
            .tint(Palette.text)
            Text("Scanning for AI fingerprints")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.textSecondary)
        }
    }
}

/// Breaking-news style band. Scrolls in the app; static in the Island.
struct TickerStrip: View {
    let display: IslandDisplay
    let isAnimated: Bool

    @State private var offset: CGFloat = 0

    var body: some View {
        let segment = "■ \(display.word)   ■ \(display.footnote.uppercased())   "
        display.color
            .frame(height: 26)
            .overlay(alignment: .leading) {
                Text(String(repeating: segment, count: 4))
                    .font(.system(size: 13, weight: .black).monospaced())
                    .foregroundStyle(Palette.canvas)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.leading, 10)
                    .offset(x: offset)
            }
            .clipShape(.rect(cornerRadius: 6))
            .onAppear {
                guard isAnimated else { return }
                withAnimation(.linear(duration: 9).repeatForever(autoreverses: false)) { offset = -320 }
            }
    }
}

struct KickerText: View {
    let text: String
    var color: Color = Palette.textSecondary

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .bold).monospaced())
            .kerning(2)
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

struct FootnoteText: View {
    let text: String
    var isCentered: Bool = false

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Palette.textSecondary)
            .lineLimit(2)
            .multilineTextAlignment(isCentered ? .center : .leading)
            .frame(maxWidth: .infinity, alignment: isCentered ? .center : .leading)
    }
}

/// "100% ai · Likely Midjourney" row under the classic layout.
struct ClassicFooter: View {
    let display: IslandDisplay

    var body: some View {
        HStack(spacing: 8) {
            if display.showsPercentChip {
                Text("\(Int((display.ringProgress * 100).rounded()))%")
                    .font(.system(size: 15, weight: .heavy).monospacedDigit())
                    .foregroundStyle(display.color)
                Text(display.label.lowercased())
                    .foregroundStyle(Palette.textSecondary)
                Spacer(minLength: 4)
                if let tool = display.toolText {
                    Text(tool)
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                }
            } else {
                Text(display.footnote)
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
        }
        .font(.system(size: 13, weight: .semibold))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
