import SwiftUI

/// In-app twin of the expanded Dynamic Island: drops from the top when a check finishes inside the app.
/// Drawn from the same regions as the real Island, so it follows the style chosen in Advanced Settings.
struct VerdictBannerView: View {
    let banner: VerdictBanner
    let style: IslandStyle
    let onTap: () -> Void
    let onDismiss: () -> Void

    @State private var landed: Bool = false

    var body: some View {
        Button(action: onTap) {
            IslandExpandedPreview(state: banner.kind.state, style: style)
                .scaleEffect(landed ? 1 : 0.92)
        }
        .buttonStyle(PressableStyle())
        .padding(.horizontal, 10)
        .gesture(
            DragGesture(minimumDistance: 10).onEnded { value in
                if value.translation.height < -12 { onDismiss() }
            }
        )
        .onAppear {
            withAnimation(.spring(response: 0.36, dampingFraction: 0.5).delay(0.05)) { landed = true }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Swipe up to dismiss")
    }
}
