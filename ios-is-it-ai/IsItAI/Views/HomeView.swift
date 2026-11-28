import PhotosUI
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Binding var selectedTab: AppTab
    @State private var pickerItem: PhotosPickerItem?
    @State private var pulse: Bool = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    header
                    if model.permissions.attentionCount > 0 {
                        attentionBar
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    statusRow
                    statTiles
                    checkButton
                    recent
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
                .animation(.snappy, value: model.permissions.attentionCount)
            }
            .scrollIndicators(.hidden)
            .background(ScanlineBackground())
            .navigationDestination(for: CheckRecord.self) { record in
                CheckDetailView(record: record)
            }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        await model.check(imageData: data, source: .library)
                    }
                    pickerItem = nil
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Is it AI?")
                    .font(.system(size: 36, weight: .black))
                    .foregroundStyle(Palette.text)
                Text("Your alarm system for the feed")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
            }
            Spacer()
            if model.stats.streak > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                    Text("\(model.stats.streak)")
                        .monospacedDigit()
                }
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(Palette.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .glassCard(cornerRadius: 20)
                .accessibilityLabel("\(model.stats.streak) day streak")
            }
        }
        .padding(.top, 8)
    }

    /// Slim warning when something the Action Button flow needs got switched off.
    private var attentionBar: some View {
        let count = model.permissions.attentionCount
        let first = model.permissions.rows.first { $0.status == .off }
        return HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Palette.alarm)
            VStack(alignment: .leading, spacing: 1) {
                Text(count == 1 ? "1 permission needs attention" : "\(count) permissions need attention")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(Palette.text)
                if let first {
                    Text("\(first.title) is off")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            Spacer(minLength: 6)
            Button {
                if count == 1, let first {
                    model.permissions.fix(first.kind)
                } else {
                    selectedTab = .setup
                }
            } label: {
                Text("Fix")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(Palette.canvas)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 34)
                    .background(Palette.alarm, in: .capsule)
            }
            .buttonStyle(PressableStyle())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassCard(cornerRadius: 18, tint: Palette.alarm)
    }

    private var statusRow: some View {
        let ready = model.hasUsedShortcut
        return Button {
            selectedTab = .setup
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(ready ? Palette.signal : Palette.textSecondary)
                        .frame(width: 8, height: 8)
                    Circle()
                        .stroke(ready ? Palette.signal : Palette.textSecondary, lineWidth: 1.5)
                        .frame(width: 8, height: 8)
                        .scaleEffect(pulse ? 2.6 : 1)
                        .opacity(pulse ? 0 : 0.8)
                }
                Text(ready ? "Action Button ready · Hold to check" : "Set up the Action Button · 30 sec")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.textSecondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .glassCard(cornerRadius: 18)
        }
        .buttonStyle(PressableStyle())
        .onAppear {
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { pulse = true }
        }
    }

    private var statTiles: some View {
        let stats = model.stats
        return HStack(spacing: 12) {
            StatTile(title: "Fakes caught", value: stats.fakes, suffix: "", color: stats.fakes > 0 ? Palette.alarm : Palette.text, caption: "of \(stats.total) checks")
            StatTile(title: "Fake rate this week", value: stats.weeklyFakeRate, suffix: "%", color: Palette.text, caption: "\(stats.weeklyTotal) checked")
        }
    }

    private var checkButton: some View {
        PhotosPicker(selection: $pickerItem, matching: .any(of: [.images, .screenshots])) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(Palette.canvas).frame(width: 48, height: 48)
                    if model.isChecking {
                        ProgressView().tint(Palette.text)
                    } else {
                        Image(systemName: "viewfinder")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(Palette.text)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.isChecking ? "Checking…" : "Check a Photo")
                        .font(.system(size: 21, weight: .heavy))
                    Text("Pick a screenshot from your library")
                        .font(.system(size: 13, weight: .medium))
                        .opacity(0.7)
                }
                .foregroundStyle(Palette.canvas)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Palette.canvas)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(Palette.text, in: .rect(cornerRadius: 26))
        }
        .buttonStyle(PressableStyle())
        .disabled(model.isChecking)
        .accessibilityLabel("Check a Photo")
    }

    @ViewBuilder
    private var recent: some View {
        VStack(spacing: 10) {
            HStack {
                SectionLabel(text: "Recent verdicts")
                if !model.records.isEmpty {
                    Button("See all") { selectedTab = .history }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.text)
                }
            }
            if model.records.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "eye")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                    Text("No checks yet")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Palette.text)
                    Text("Hold the Action Button on any post, or check a photo above.")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(28)
                .frame(maxWidth: .infinity)
                .glassCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(model.records.prefix(3)) { record in
                        NavigationLink(value: record) {
                            RecordRow(record: record)
                        }
                        .buttonStyle(.plain)
                        if record.id != model.records.prefix(3).last?.id {
                            Divider().overlay(Palette.hairline).padding(.leading, 82)
                        }
                    }
                }
                .glassCard()
            }
        }
    }
}

private struct StatTile: View {
    let title: String
    let value: Int
    let suffix: String
    let color: Color
    let caption: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.textSecondary)
            CountUpText(value: value, suffix: suffix, size: 44, color: color)
            Text(caption)
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(Palette.textSecondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
}
