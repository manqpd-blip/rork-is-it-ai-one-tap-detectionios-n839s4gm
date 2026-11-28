import SwiftUI

/// Every way to restyle how a verdict lands in the Dynamic Island, with a live preview on top.
struct AdvancedSettingsView: View {
    @Environment(AppModel.self) private var model

    @State private var previewIndex: Int = 0
    @State private var testKind: IslandTestKind = .ai
    @State private var testMessage: String?
    @State private var isSendingTest: Bool = false
    @State private var showResetConfirm: Bool = false

    private static let previewCycle: [IslandTestKind] = [.ai, .real, .deepfake, .unclear, .error]

    private var previewKind: IslandTestKind { Self.previewCycle[previewIndex % Self.previewCycle.count] }

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(spacing: 22) {
                livePreview
                smartCropSection
                maxAccuracySection
                percentagesSection
                layoutSection
                themeSection
                wordingSection
                checkingSection
                timingSection
                soundSection
                detailsSection
                testSection
                diagnosticsLink
                Button {
                    showResetConfirm = true
                } label: {
                    Label("Reset to defaults", systemImage: "arrow.counterclockwise")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(ScanlineBackground(tint: previewTint))
        .navigationTitle("Advanced")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: model.islandStyle)
        .confirmationDialog("Reset all Island settings?", isPresented: $showResetConfirm, titleVisibility: .visible) {
            Button("Reset", role: .destructive) { model.resetIslandStyle() }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.6))
                withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { previewIndex += 1 }
            }
        }
    }

    private var previewTint: Color {
        let display = IslandDisplay(state: previewKind.state, style: model.islandStyle)
        return display.color
    }

    // MARK: Live preview

    private var livePreview: some View {
        VStack(spacing: 12) {
            IslandExpandedPreview(state: previewKind.state, style: model.islandStyle)
                .id("\(previewIndex)-\(model.islandStyle.hashValue)")
                .transition(.scale(scale: 0.9, anchor: .top).combined(with: .opacity))
            HStack(spacing: 14) {
                IslandCompactPreview(state: previewKind.state, style: model.islandStyle)
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    ForEach(Array(Self.previewCycle.enumerated()), id: \.offset) { index, kind in
                        Button {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { previewIndex = index }
                        } label: {
                            Circle()
                                .fill(previewKind == kind ? Palette.text : Palette.surfaceRaised)
                                .frame(width: 8, height: 8)
                                .frame(width: 22, height: 44)
                        }
                        .accessibilityLabel("Preview \(kind.title)")
                    }
                }
            }
            IslandLockPreview(state: previewKind.state, style: model.islandStyle)
        }
        .padding(.top, 8)
    }

    // MARK: Sections

    private var layoutSection: some View {
        SettingsSection(title: "Layout") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(IslandLayout.allCases) { layout in
                    OptionTile(isSelected: model.islandStyle.layout == layout, title: layout.title, caption: layout.caption) {
                        IslandThumbnail(state: previewKind.state, style: model.islandStyle.with(\.layout, layout))
                    } action: {
                        withAnimation(.snappy) { model.islandStyle.layout = layout }
                    }
                }
            }
        }
    }

    private var themeSection: some View {
        SettingsSection(title: "Colors") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(IslandTheme.allCases) { theme in
                    OptionTile(isSelected: model.islandStyle.theme == theme, title: theme.title, caption: nil) {
                        HStack(spacing: 6) {
                            ForEach(Array(theme.swatches.enumerated()), id: \.offset) { _, color in
                                Circle()
                                    .fill(color)
                                    .frame(width: 22, height: 22)
                                    .shadow(color: color.opacity(0.6), radius: 6)
                            }
                        }
                        .frame(height: 50)
                    } action: {
                        withAnimation(.snappy) { model.islandStyle.theme = theme }
                    }
                }
            }
        }
    }

    private var wordingSection: some View {
        @Bindable var model = model
        return SettingsSection(title: "Wording") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(IslandWording.allCases) { wording in
                    let sample = model.islandStyle.with(\.wording, wording)
                    OptionTile(isSelected: model.islandStyle.wording == wording, title: wording.title, caption: nil) {
                        HStack(spacing: 8) {
                            Text(sample.word(for: .ai))
                                .foregroundStyle(sample.color(for: .ai))
                            Text(sample.word(for: .real))
                                .foregroundStyle(sample.color(for: .real))
                        }
                        .font(.system(size: 18, weight: .black))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(height: 50)
                    } action: {
                        withAnimation(.snappy) { model.islandStyle.wording = wording }
                    }
                }
            }
            if model.islandStyle.wording == .custom {
                VStack(spacing: 8) {
                    CustomWordField(label: "Real", color: model.islandStyle.color(for: .real), text: $model.islandStyle.customReal)
                    CustomWordField(label: "AI", color: model.islandStyle.color(for: .ai), text: $model.islandStyle.customAI)
                    CustomWordField(label: "Deepfake", color: model.islandStyle.color(for: .deepfake), text: $model.islandStyle.customDeepfake)
                    CustomWordField(label: "Unclear", color: model.islandStyle.color(for: .unclear), text: $model.islandStyle.customUnclear)
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    private var checkingSection: some View {
        SettingsSection(title: "While checking") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(CheckingAnimation.allCases) { animation in
                    OptionTile(isSelected: model.islandStyle.checking == animation, title: animation.title, caption: nil) {
                        CheckingIndicator(animation: animation, startedAt: Date(), size: 44, lineWidth: 4)
                            .frame(height: 50)
                    } action: {
                        withAnimation(.snappy) { model.islandStyle.checking = animation }
                    }
                }
            }
        }
    }

    private var timingSection: some View {
        @Bindable var model = model
        return SettingsSection(title: "Stays up for") {
            VStack(spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(Int(model.islandStyle.lingerSeconds))")
                        .font(.system(size: 40, weight: .black).monospacedDigit())
                        .foregroundStyle(Palette.text)
                        .contentTransition(.numericText(value: model.islandStyle.lingerSeconds))
                        .animation(.snappy, value: model.islandStyle.lingerSeconds)
                    Text("seconds")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                    Spacer()
                }
                Slider(value: $model.islandStyle.lingerSeconds, in: 3...15, step: 1) {
                    Text("Seconds")
                } minimumValueLabel: {
                    Text("3s")
                } maximumValueLabel: {
                    Text("15s")
                }
                .tint(Palette.text)
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(Palette.textSecondary)
            }
            .padding(16)
            .glassCard()
        }
    }

    private var smartCropSection: some View {
        @Bindable var model = model
        let status = IntelligenceSupport.status
        return SettingsSection(title: "Smart Crop") {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: $model.smartCrop) {
                    SettingLabel(symbol: model.smartCrop ? "crop" : "rectangle.dashed", title: "Check only the photo or video", subtitle: "Cuts away app headers, captions and buttons on screenshots")
                }
                .tint(Palette.signal)
                Divider().overlay(Palette.hairline)
                HStack(spacing: 10) {
                    Image(systemName: status.isReady ? "sparkles" : "eye.circle")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(status.isReady ? Palette.signal : Palette.textSecondary)
                        .frame(width: 28)
                    Text(status.line)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .opacity(model.smartCrop ? 1 : 0.45)
            }
            .padding(16)
            .glassCard()
            .animation(.snappy, value: model.smartCrop)
        }
    }

    private var maxAccuracySection: some View {
        @Bindable var model = model
        return SettingsSection(title: "Max Accuracy") {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: $model.maxAccuracy) {
                    SettingLabel(symbol: model.maxAccuracy ? "square.on.square.fill" : "square.on.square", title: "Two screenshots per press", subtitle: "Both are checked at once and the scores averaged")
                }
                .tint(Palette.signal)
                HStack(spacing: 10) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 28)
                    Text(model.maxAccuracy && model.shouldUpdateShortcut
                         ? "Uses 2 checks per press. Update your shortcut in Setup to send the second screenshot."
                         : "Uses 2 checks per press. Helps most on videos, where the two screenshots catch different frames.")
                        .font(.system(size: 12, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(model.maxAccuracy && model.shouldUpdateShortcut ? Palette.caution : Palette.textSecondary)
            }
            .padding(16)
            .glassCard(tint: model.maxAccuracy ? Palette.signal : nil)
            .animation(.snappy, value: model.maxAccuracy)
        }
    }

    private var percentagesSection: some View {
        @Bindable var model = model
        return SettingsSection(title: "Percentages") {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: $model.realPercentages) {
                    SettingLabel(
                        symbol: "percent",
                        title: "Show real percentages",
                        subtitle: model.realPercentages
                            ? "Verdicts show the detector's actual score, e.g. “It's 34% AI”"
                            : "Verdicts round off to a clean 100%"
                    )
                }
                .tint(Palette.signal)
            }
            .padding(16)
            .glassCard()
            .animation(.snappy, value: model.realPercentages)
        }
    }

    private var soundSection: some View {
        @Bindable var model = model
        return SettingsSection(title: "Sound & haptics") {
            VStack(spacing: 14) {
                Toggle(isOn: $model.islandStyle.alertSound) {
                    SettingLabel(symbol: model.islandStyle.alertSound ? "speaker.wave.2.fill" : "speaker.slash.fill", title: "Alert sound", subtitle: "Plays when the verdict lands")
                }
                .tint(Palette.signal)
                Divider().overlay(Palette.hairline)
                VStack(alignment: .leading, spacing: 10) {
                    SettingLabel(symbol: "iphone.radiowaves.left.and.right", title: "Haptic strength", subtitle: "In-app verdicts and the share sheet")
                    Picker("Haptic strength", selection: $model.islandStyle.haptics) {
                        ForEach(HapticStrength.allCases) { strength in
                            Text(strength.title).tag(strength)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: model.islandStyle.haptics) { _, strength in
                        Haptics.verdict(.ai, strength: strength)
                    }
                }
            }
            .padding(16)
            .glassCard()
        }
    }

    private var detailsSection: some View {
        @Bindable var model = model
        return SettingsSection(title: "Details") {
            Toggle(isOn: $model.islandStyle.showTool) {
                SettingLabel(symbol: "wand.and.stars", title: "Show likely AI tool", subtitle: "e.g. \u{201C}Likely Midjourney\u{201D}")
            }
            .tint(Palette.signal)
            .padding(16)
            .glassCard()
        }
    }

    private var testSection: some View {
        SettingsSection(title: "Try it for real") {
            VStack(spacing: 12) {
                Picker("Verdict", selection: $testKind) {
                    ForEach(IslandTestKind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                PrimaryButton(title: isSendingTest ? "Sending…" : "Send test to Island", symbol: "platter.filled.top.iphone") {
                    sendTest()
                }
                .disabled(isSendingTest)
                Button {
                    model.previewBanner(testKind)
                } label: {
                    Text("Preview in-app banner")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                if let testMessage {
                    Text(testMessage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .transition(.opacity)
                }
            }
            .padding(16)
            .glassCard()
        }
    }

    private var diagnosticsLink: some View {
        NavigationLink(value: SetupRoute.diagnostics) {
            HStack(spacing: 14) {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Palette.text)
                    .frame(width: 44, height: 44)
                    .background(Palette.surfaceRaised, in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Diagnostics")
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundStyle(Palette.text)
                    Text("Stress test, press recorder, export debug")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.textSecondary)
            }
            .padding(14)
            .glassCard()
        }
        .buttonStyle(PressableStyle())
    }

    private func sendTest() {
        isSendingTest = true
        let kind = testKind
        Task {
            let problem = await model.sendIslandTest(kind)
            withAnimation(.snappy) {
                testMessage = problem ?? "Swipe home now. Your \(kind.title.lowercased()) verdict lands in the Island in 4 seconds."
            }
            isSendingTest = false
        }
    }
}

// MARK: - Building blocks

private struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: title)
            content()
        }
    }
}

/// A tappable picture tile for one option.
private struct OptionTile<Preview: View>: View {
    let isSelected: Bool
    let title: String
    let caption: String?
    @ViewBuilder let preview: () -> Preview
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                preview()
                    .frame(maxWidth: .infinity)
                VStack(spacing: 1) {
                    Text(title)
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(Palette.text)
                    if let caption {
                        Text(caption)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Palette.textSecondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(Palette.surface, in: .rect(cornerRadius: 18))
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(isSelected ? Palette.text : Palette.hairline, lineWidth: isSelected ? 2 : 1)
            }
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Palette.canvas, Palette.text)
                        .padding(6)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .clipShape(.rect(cornerRadius: 18))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SettingLabel: View {
    let symbol: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Palette.text)
                .frame(width: 28)
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(Palette.text)
                Text(subtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
            }
        }
    }
}

private struct CustomWordField: View {
    let label: String
    let color: Color
    @Binding var text: String

    var body: some View {
        HStack(spacing: 12) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(label)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 74, alignment: .leading)
            TextField(label, text: $text)
                .font(.system(size: 17, weight: .black))
                .foregroundStyle(color)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onChange(of: text) { _, newValue in
                    if newValue.count > IslandStyle.customLimit {
                        text = String(newValue.prefix(IslandStyle.customLimit))
                    }
                }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 50)
        .glassCard(cornerRadius: 14)
    }
}
