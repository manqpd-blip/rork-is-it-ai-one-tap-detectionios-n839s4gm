import SwiftUI

/// Black canvas with a faint scan-line texture and a soft top glow.
struct ScanlineBackground: View {
    var tint: Color = Palette.signal

    var body: some View {
        ZStack {
            Palette.canvas
            RadialGradient(colors: [tint.opacity(0.10), .clear], center: .top, startRadius: 0, endRadius: 420)
            Canvas { context, size in
                var y: CGFloat = 0
                while y < size.height {
                    context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.white.opacity(0.025)))
                    y += 4
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// Squishes on press with a light haptic.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

extension View {
    /// Liquid Glass card on iOS 26, dark material surface before that.
    @ViewBuilder
    func glassCard(cornerRadius: CGFloat = 22, tint: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.tint(tint?.opacity(0.18)), in: .rect(cornerRadius: cornerRadius))
        } else {
            self
                .background(Palette.surface, in: .rect(cornerRadius: cornerRadius))
                .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(Palette.hairline))
        }
    }
}

/// Uppercase monospaced label used above sections.
struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 12, weight: .bold).monospaced())
            .kerning(1.6)
            .foregroundStyle(Palette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Number that counts up from zero when it appears.
struct CountUpText: View {
    let value: Int
    var suffix: String = ""
    var size: CGFloat = 40
    var color: Color = Palette.text

    @State private var shown: Int = 0

    var body: some View {
        Text("\(shown)\(suffix)")
            .font(.system(size: size, weight: .black).monospacedDigit())
            .foregroundStyle(color)
            .contentTransition(.numericText(value: Double(shown)))
            .onAppear {
                withAnimation(.snappy(duration: 0.8).delay(0.1)) { shown = value }
            }
            .onChange(of: value) { _, newValue in
                withAnimation(.snappy) { shown = newValue }
            }
    }
}

/// Async thumbnail loaded from the shared history folder.
struct RecordThumbnail: View {
    let record: CheckRecord
    var size: CGFloat = 56

    @State private var image: UIImage?

    var body: some View {
        Palette.surfaceRaised
            .frame(width: size, height: size)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .allowsHitTesting(false)
                } else {
                    Image(systemName: "photo")
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            .clipShape(.rect(cornerRadius: 12))
            .task(id: record.id) {
                let url = HistoryRepository.imageURL(for: record)
                let loaded = await Task.detached(priority: .utility) { () -> UIImage? in
                    guard let data = try? Data(contentsOf: url) else { return nil }
                    return UIImage(data: data)?.preparingThumbnail(of: CGSize(width: 180, height: 180))
                }.value
                image = loaded
            }
    }
}

/// Row used on Home and History.
struct RecordRow: View {
    let record: CheckRecord

    var body: some View {
        HStack(spacing: 14) {
            RecordThumbnail(record: record)
            VStack(alignment: .leading, spacing: 4) {
                Text(record.displayTitle)
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(record.date, format: .dateTime.hour().minute())
                    if let tool = record.likelyTool {
                        Text("·")
                        Text(tool).lineLimit(1)
                    }
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.textSecondary)
            }
            Spacer(minLength: 8)
            VerdictTag(verdict: record.verdict, percent: record.shownPercent)
        }
        .padding(12)
        .contentShape(.rect)
    }
}

/// One live permission row: icon, title, reason, status and a Fix button.
struct PermissionRowView: View {
    let row: PermissionRow
    let onFix: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: row.symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(row.status == .on ? Palette.text : row.status.color)
                .frame(width: 36, height: 36)
                .background(Palette.surfaceRaised, in: .rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title)
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(Palette.text)
                Text(row.detail)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 6)
            if let fix = row.fixTitle {
                Button(fix, action: onFix)
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(row.status == .off ? Palette.canvas : Palette.text)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .background(row.status == .off ? row.status.color : Palette.surfaceRaised, in: .capsule)
                    .buttonStyle(PressableStyle())
            }
            Image(systemName: row.status.symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(row.status.color)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 22)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

/// Green/red/amber verdict pill.
struct VerdictTag: View {
    let verdict: Verdict
    var percent: Int = 100

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(verdict.color).frame(width: 6, height: 6)
            Text(verdict.tagText(percent: percent))
                .font(.system(size: 12, weight: .heavy).monospacedDigit())
        }
        .foregroundStyle(verdict.color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(verdict.color.opacity(0.14), in: .capsule)
    }
}
