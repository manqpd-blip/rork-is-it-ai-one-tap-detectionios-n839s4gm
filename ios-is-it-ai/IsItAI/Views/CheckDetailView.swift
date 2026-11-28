import SwiftUI

struct CheckDetailView: View {
    let record: CheckRecord
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var fullImage: UIImage?
    /// History shows what was actually checked — the cropped area. Tap to see the full screenshot instead.
    @State private var showCrop: Bool = true
    @State private var showScoreInfo: Bool = false
    @State private var outlineDrawn: Bool = false
    @State private var progress: Double = 0
    @State private var stampLanded: Bool = false
    @State private var confirmDelete: Bool = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                screenshot
                verdictCard
                breakdown
                actions
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(ScanlineBackground(tint: record.verdict.color))
        .navigationTitle(record.date.formatted(.dateTime.month().day().hour().minute()))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            image = model.image(for: record)
            fullImage = model.fullImage(for: record)
            withAnimation(.spring(response: 0.6, dampingFraction: 0.75).delay(0.3)) { outlineDrawn = true }
            withAnimation(.easeOut(duration: 1.0).delay(0.15)) { progress = record.shownConfidence }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.45).delay(0.7)) { stampLanded = true }
        }
        .sensoryFeedback(trigger: stampLanded) { _, landed in
            landed ? (record.verdict.isFake ? .impact(weight: .heavy) : .impact(weight: .light)) : nil
        }
        .confirmationDialog("Delete this check?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                model.delete(record)
                dismiss()
            }
        }
    }

    private var screenshot: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let fullImage, let crop = record.crop, crop.isCropped {
                    outlined(fullImage, crop: crop)
                } else if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: 22))
                } else {
                    Palette.surface
                        .frame(height: 320)
                        .clipShape(.rect(cornerRadius: 22))
                }
            }
            .frame(maxHeight: 440)
            .frame(maxWidth: .infinity)

            VerdictStampView(text: record.verdict.stamp, color: record.verdict.color, fontSize: 26)
                .background(Palette.canvas.opacity(0.55), in: .rect(cornerRadius: 6))
                .scaleEffect(stampLanded ? 1 : 2.6)
                .opacity(stampLanded ? 1 : 0)
                .offset(x: -14, y: 18)
        }
        .padding(.top, 8)
    }

    /// The cropped area first; tap for the full screenshot, dimmed, with the checked area bracketed in the verdict colour.
    private func outlined(_ full: UIImage, crop: CropInfo) -> some View {
        let color = record.verdict.color
        return ZStack(alignment: .bottomLeading) {
            Group {
                if showCrop, let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        .overlay(alignment: .bottomTrailing) {
                            // Where this crop came from, at a glance.
                            MiniOverview(full: full, crop: crop, color: color)
                                .padding(10)
                                .transition(.opacity.combined(with: .scale(scale: 0.9)))
                        }
                } else {
                    Image(uiImage: full)
                        .resizable()
                        .scaledToFit()
                        .overlay {
                            GeometryReader { geo in
                                let rect = CGRect(
                                    x: crop.x * geo.size.width, y: crop.y * geo.size.height,
                                    width: crop.width * geo.size.width, height: crop.height * geo.size.height
                                )
                                Path { path in
                                    path.addRect(CGRect(origin: .zero, size: geo.size))
                                    path.addRoundedRect(in: rect, cornerSize: CGSize(width: 8, height: 8))
                                }
                                .fill(Color.black.opacity(outlineDrawn ? 0.62 : 0), style: FillStyle(eoFill: true))
                                CornerBrackets(rect: rect.insetBy(dx: outlineDrawn ? 0 : -14, dy: outlineDrawn ? 0 : -14))
                                    .stroke(color, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                                    .shadow(color: color.opacity(0.7), radius: 8)
                                    .opacity(outlineDrawn ? 1 : 0)
                            }
                        }
                        .transition(.opacity)
                }
            }
            .clipShape(.rect(cornerRadius: 22))

            HStack(spacing: 6) {
                Image(systemName: showCrop ? "rectangle.dashed" : crop.method.symbol)
                Text(showCrop ? "Sent to the detector" : crop.method.tag)
                Image(systemName: "hand.tap")
                    .opacity(0.6)
            }
            .font(.system(size: 12, weight: .heavy))
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.ultraThinMaterial, in: .capsule)
            .padding(12)
            .contentTransition(.opacity)
        }
        .contentShape(.rect)
        .onTapGesture {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { showCrop.toggle() }
        }
        .sensoryFeedback(.selection, trigger: showCrop)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(showCrop ? "Checked image. Tap to show the full screenshot." : "Full screenshot with the checked area outlined. Tap to show only the checked image.")
    }

    private var verdictCard: some View {
        HStack(spacing: 18) {
            ConfidenceRingView(progress: progress, color: record.verdict.color, lineWidth: 9) {
                VStack(spacing: 0) {
                    Text("\(Int((progress * 100).rounded()))%")
                    // Ring target is record.shownConfidence, so this lands on the real percentage when that setting is on.
                        .font(.system(size: 24, weight: .black).monospacedDigit())
                        .foregroundStyle(record.verdict.color)
                        .contentTransition(.numericText(value: progress))
                    Text("verdict")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            .frame(width: 104, height: 104)

            VStack(alignment: .leading, spacing: 6) {
                Text(record.displayTitle)
                    .font(.system(size: 28, weight: .black))
                    .foregroundStyle(record.verdict.color)
                    .fixedSize(horizontal: false, vertical: true)
                if model.realPercentages {
                    Button {
                        withAnimation(.snappy) { showScoreInfo.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: showScoreInfo ? "info.circle.fill" : "info.circle")
                            Text(showScoreInfo ? "Hide" : "What's this score?")
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                    }
                    .buttonStyle(.plain)
                    if showScoreInfo {
                        Text("The detector's raw estimate for this image, not a certainty. Detection scores can be off by about ±10 points either way, so read it as a strong signal — not proof.")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                if let tool = record.likelyTool {
                    Label("Likely \(tool)", systemImage: "wand.and.stars")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.text)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .glassCard(cornerRadius: 26, tint: record.verdict.color)
    }

    private var breakdown: some View {
        VStack(spacing: 14) {
            SectionLabel(text: "Details")
            HStack {
                Text("Verdict")
                    .foregroundStyle(Palette.textSecondary)
                Spacer()
                Text(record.verdict.shortLabel)
                    .foregroundStyle(record.verdict.color)
            }
            .font(.system(size: 14, weight: .semibold))
            HStack {
                Text("Source")
                    .foregroundStyle(Palette.textSecondary)
                Spacer()
                Text(sourceLabel)
                    .foregroundStyle(Palette.text)
            }
            .font(.system(size: 14, weight: .semibold))
            if let crop = record.crop {
                HStack {
                    Text("Checked area")
                        .foregroundStyle(Palette.textSecondary)
                    Spacer()
                    Label(crop.method.tag, systemImage: crop.method.symbol)
                        .foregroundStyle(Palette.text)
                }
                .font(.system(size: 14, weight: .semibold))
            }
            if let samples = record.samples {
                HStack {
                    Text("Max Accuracy")
                        .foregroundStyle(Palette.textSecondary)
                    Spacer()
                    Text(samples >= 2 ? "2 screenshots averaged" : "1 of 2 screenshots")
                        .foregroundStyle(Palette.text)
                }
                .font(.system(size: 14, weight: .semibold))
            }
        }
        .padding(18)
        .glassCard()
    }

    private var sourceLabel: String {
        switch record.source {
        case .shortcut: "Action Button"
        case .share: "Share sheet"
        case .library: "Photo library"
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            ShareLink(item: shareText) {
                Label("Share", systemImage: "square.and.arrow.up")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Palette.canvas)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Palette.text, in: .rect(cornerRadius: 18))
            }
            .buttonStyle(PressableStyle())
            Button {
                confirmDelete = true
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Palette.alarm)
                    .frame(width: 60, height: 52)
                    .glassCard(cornerRadius: 18)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Delete")
        }
    }

    private var shareText: String {
        var text = record.verdict.title
        if let tool = record.likelyTool { text += ", likely \(tool)" }
        return text + ". Checked with Is it AI?"
    }
}

/// Small picture-in-picture of the full screenshot with the checked area bracketed, shown over the crop.
private struct MiniOverview: View {
    let full: UIImage
    let crop: CropInfo
    let color: Color

    var body: some View {
        Image(uiImage: full)
            .resizable()
            .scaledToFit()
            .frame(width: 76)
            .overlay {
                GeometryReader { geo in
                    let rect = CGRect(
                        x: crop.x * geo.size.width, y: crop.y * geo.size.height,
                        width: crop.width * geo.size.width, height: crop.height * geo.size.height
                    )
                    CornerBrackets(rect: rect)
                        .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .shadow(color: color.opacity(0.7), radius: 2)
                }
            }
            .clipShape(.rect(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(.white.opacity(0.35), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
            .accessibilityLabel("Full screenshot with the checked area outlined. Tap to show it.")
    }
}

/// Four rounded L-shaped corners around a rect, in place of a plain box.
private struct CornerBrackets: Shape {
    var rect: CGRect

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(rect.origin.x, rect.origin.y), AnimatablePair(rect.size.width, rect.size.height)) }
        set { rect = CGRect(x: newValue.first.first, y: newValue.first.second, width: newValue.second.first, height: newValue.second.second) }
    }

    func path(in _: CGRect) -> Path {
        let arm = max(10, min(28, min(rect.width, rect.height) * 0.22))
        var path = Path()
        // Top-left
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + arm))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + arm, y: rect.minY))
        // Top-right
        path.move(to: CGPoint(x: rect.maxX - arm, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + arm))
        // Bottom-right
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - arm))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - arm, y: rect.maxY))
        // Bottom-left
        path.move(to: CGPoint(x: rect.minX + arm, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - arm))
        return path
    }
}
