import SwiftUI

/// In-app replica of the expanded Dynamic Island, built from the same regions the widget renders.
struct IslandExpandedPreview: View {
    let state: CheckActivityAttributes.ContentState
    let style: IslandStyle
    var startedAt: Date = Date()
    var isAnimated: Bool = true

    var body: some View {
        let display = IslandDisplay(state: state, style: style)
        VStack(spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
                region(.leading)
                region(.center)
                    .frame(maxWidth: .infinity)
                region(.trailing)
            }
            region(.bottom)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, minHeight: 92)
        .background(Palette.canvas, in: .rect(cornerRadius: 42))
        .overlay {
            RoundedRectangle(cornerRadius: 42)
                .strokeBorder((display.isChecking ? Palette.text : display.color).opacity(0.4), lineWidth: 1)
        }
        .shadow(color: (display.isChecking ? Color.clear : display.color).opacity(0.35), radius: 22, y: 6)
    }

    private func region(_ region: IslandRegion) -> some View {
        IslandRegionView(region: region, state: state, style: style, startedAt: startedAt, isAnimated: isAnimated)
    }
}

/// The compact pill: leading glyph, camera gap, trailing text.
struct IslandCompactPreview: View {
    let state: CheckActivityAttributes.ContentState
    let style: IslandStyle
    var startedAt: Date = Date()

    var body: some View {
        HStack(spacing: 0) {
            IslandRegionView(region: .compactLeading, state: state, style: style, startedAt: startedAt)
                .frame(minWidth: 24)
            Spacer(minLength: 96)
            IslandRegionView(region: .compactTrailing, state: state, style: style, startedAt: startedAt)
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
        .fixedSize(horizontal: true, vertical: false)
        .background(Palette.canvas, in: .capsule)
    }
}

/// Lock Screen card replica.
struct IslandLockPreview: View {
    let state: CheckActivityAttributes.ContentState
    let style: IslandStyle
    var startedAt: Date = Date()

    var body: some View {
        IslandLockScreenView(state: state, style: style, startedAt: startedAt, isAnimated: true)
            .background(Palette.canvas.opacity(0.92), in: .rect(cornerRadius: 26))
            .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(Palette.hairline))
    }
}

/// A small, non-interactive thumbnail of the expanded Island for option tiles.
struct IslandThumbnail: View {
    let state: CheckActivityAttributes.ContentState
    let style: IslandStyle
    var scale: CGFloat = 0.44

    private let baseWidth: CGFloat = 350
    private let baseHeight: CGFloat = 150

    var body: some View {
        IslandExpandedPreview(state: state, style: style, isAnimated: false)
            .frame(width: baseWidth, height: baseHeight)
            .scaleEffect(scale)
            .frame(width: baseWidth * scale, height: baseHeight * scale)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
