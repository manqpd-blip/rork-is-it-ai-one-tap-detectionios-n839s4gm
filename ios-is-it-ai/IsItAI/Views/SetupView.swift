import SwiftUI

/// Screens pushed from Setup.
enum SetupRoute: Hashable {
    case advanced
    case diagnostics
}

struct SetupView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    intro
                    if model.shouldUpdateShortcut {
                        updateShortcutCard
                    }
                    permissionsCard
                    StepCard(
                        number: 1,
                        title: SetupState.hasReadyMadeLink ? "Add the shortcut" : "Build the shortcut",
                        detail: SetupState.hasReadyMadeLink
                            ? "Tap Add Shortcut → Add Shortcut. \"\(SetupState.shortcutName)\" lands in your Shortcuts."
                            : "Four actions, about a minute. It runs silently from then on.",
                        illustration: .shortcut
                    ) {
                        if SetupState.hasReadyMadeLink {
                            PrimaryButton(title: "Add Shortcut", symbol: "plus.square.on.square") {
                                if let link = SetupState.shortcutICloudLink {
                                    openURL(link)
                                }
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(Array(SetupState.buildRecipe.enumerated()), id: \.offset) { index, line in
                                    RecipeLine(number: index + 1, text: line)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            PrimaryButton(title: "Open Shortcuts", symbol: "plus.square.on.square") {
                                if let url = SetupState.createShortcutURL { openURL(url) }
                            }
                        }
                        if let file = SetupState.bundledShortcutFile {
                            ShareLink(item: file) {
                                Label("Add from file", systemImage: "doc.badge.arrow.up")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Palette.textSecondary)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .accessibilityHint("Opens the share sheet. Choose Shortcuts to import.")
                        }
                    }
                    if model.permissions.hasActionButton {
                        StepCard(number: 2, title: "Assign the Action Button", detail: "Swipe to Shortcut → Choose a Shortcut → \"\(SetupState.shortcutName)\".", illustration: .actionButton) {
                            SecondaryButton(title: "Open Action Button Settings", symbol: "button.vertical.left.press.fill") {
                                SystemSettings.openActionButton()
                            }
                        }
                        StepCard(number: 3, title: "Back Tap (optional)", detail: "A second trigger: Accessibility → Touch → Back Tap → Double Tap → \"\(SetupState.shortcutName)\".", illustration: .backTap) {
                            SecondaryButton(title: "Open Back Tap Settings", symbol: "hand.tap.fill") {
                                SystemSettings.openBackTap()
                            }
                        }
                    } else {
                        StepCard(number: 2, title: "Set up Back Tap", detail: "No Action Button on this iPhone. Accessibility → Touch → Back Tap → Double Tap → \"\(SetupState.shortcutName)\". Then double-tap the back of your phone to check.", illustration: .backTap) {
                            SecondaryButton(title: "Open Back Tap Settings", symbol: "hand.tap.fill") {
                                SystemSettings.openBackTap()
                            }
                        }
                    }
                    StepCard(number: model.permissions.hasActionButton ? 4 : 3, title: "Test it now", detail: "Runs a real check on a sample photo and drops the verdict from the top.", illustration: .test) {
                        PrimaryButton(title: model.isChecking ? "Checking…" : "Test it now", symbol: "bolt.fill") {
                            Task { await model.runTestCheck() }
                        }
                        .disabled(model.isChecking)
                    }
                    siriHint
                    advancedLinks
                    Button {
                        model.showOnboarding()
                    } label: {
                        Label("Replay setup guide", systemImage: "play.circle")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .background(ScanlineBackground())
            .navigationTitle("Setup")
            .navigationDestination(for: SetupRoute.self) { route in
                switch route {
                case .advanced: AdvancedSettingsView()
                case .diagnostics: DiagnosticsView()
                }
            }
        }
    }

    private var advancedLinks: some View {
        VStack(spacing: 0) {
            NavigationLink(value: SetupRoute.advanced) {
                LinkRow(symbol: "slider.horizontal.3", title: "Advanced", subtitle: "Restyle how verdicts land in the Dynamic Island")
            }
            Divider().overlay(Palette.hairline).padding(.leading, 72)
            NavigationLink(value: SetupRoute.diagnostics) {
                LinkRow(symbol: "waveform.path.ecg", title: "Diagnostics", subtitle: "Stress test, press recorder, export debug")
            }
        }
        .buttonStyle(PressableStyle())
        .glassCard()
    }

    /// Live status of everything the Action Button flow needs, with one-tap fixes.
    private var permissionsCard: some View {
        let permissions = model.permissions
        let attention = permissions.attentionCount
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                SectionLabel(text: "Permissions")
                Text(attention == 0 ? "ALL GOOD" : "\(attention) OFF")
                    .font(.system(size: 11, weight: .heavy).monospaced())
                    .foregroundStyle(attention == 0 ? Palette.signal : Palette.alarm)
                    .fixedSize()
            }
            .padding(.bottom, 4)
            ForEach(permissions.rows) { row in
                PermissionRowView(row: row) { permissions.fix(row.kind) }
                if row.id != permissions.rows.last?.id {
                    Divider().overlay(Palette.hairline).padding(.leading, 48)
                }
            }
        }
        .padding(16)
        .glassCard(tint: attention > 0 ? Palette.alarm : nil)
        .animation(.snappy, value: attention)
    }

    /// Shown while the old one-screenshot shortcut is in use.
    private var updateShortcutCard: some View {
        let hasNewLink = SetupState.latestShortcutLinkVersion >= 2
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Palette.caution)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Update your shortcut")
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundStyle(Palette.text)
                    Text(hasNewLink
                         ? "A faster version is ready. It takes two screenshots for Max Accuracy and never shows a Shortcuts banner."
                         : "Max Accuracy needs a second screenshot. Until you update, each press checks one screenshot.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if hasNewLink {
                PrimaryButton(title: "Get the new shortcut", symbol: "plus.square.on.square") {
                    if let link = SetupState.shortcutICloudLink { openURL(link) }
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    RecipeLine(number: 1, text: "Open \"\(SetupState.shortcutName)\" in Shortcuts")
                    RecipeLine(number: 2, text: "Add a second Take Screenshot right after the first")
                    RecipeLine(number: 3, text: "In Check Screenshot, tap the arrow and set Second Screenshot to it")
                }
                SecondaryButton(title: "Open Shortcuts", symbol: "square.2.layers.3d") {
                    if let url = URL(string: "shortcuts://") { openURL(url) }
                }
            }
        }
        .padding(16)
        .glassCard(tint: Palette.caution)
    }

    private var intro: some View {
        HStack(spacing: 12) {
            Image(systemName: model.hasUsedShortcut ? "checkmark.circle.fill" : "hand.point.up.left.fill")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(model.hasUsedShortcut ? Palette.signal : Palette.text)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.hasUsedShortcut ? "You're all set" : "30 seconds to one-press checks")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(Palette.text)
                Text("Hold the button on any post. The verdict shows up in the Dynamic Island and you stay in the app.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .glassCard(tint: model.hasUsedShortcut ? Palette.signal : nil)
        .padding(.top, 4)
    }

    private var siriHint: some View {
        HStack(spacing: 12) {
            Image(systemName: "waveform")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Palette.text)
            Text("Or just say \"Hey Siri, Is it AI?\".")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.textSecondary)
            Spacer()
        }
        .padding(16)
        .glassCard()
    }
}

struct RecipeLine: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)")
                .font(.system(size: 12, weight: .black).monospacedDigit())
                .foregroundStyle(Palette.canvas)
                .frame(width: 20, height: 20)
                .background(Palette.caution, in: .circle)
            Text(text)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct LinkRow: View {
    let symbol: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(Palette.text)
                .frame(width: 44, height: 44)
                .background(Palette.surfaceRaised, in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(Palette.text)
                Text(subtitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Palette.textSecondary)
        }
        .padding(14)
        .contentShape(.rect)
    }
}

enum StepIllustration {
    case shortcut, actionButton, backTap, test
}

private struct StepCard<Actions: View>: View {
    let number: Int
    let title: String
    let detail: String
    let illustration: StepIllustration
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Text("\(number)")
                    .font(.system(size: 15, weight: .black).monospacedDigit())
                    .foregroundStyle(Palette.canvas)
                    .frame(width: 28, height: 28)
                    .background(Palette.text, in: .circle)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(Palette.text)
                    Text(detail)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                StepIllustrationView(kind: illustration)
                    .frame(width: 64, height: 64)
            }
            actions()
        }
        .padding(16)
        .glassCard()
    }
}

/// Small looping illustration for each setup step.
private struct StepIllustrationView: View {
    let kind: StepIllustration
    @State private var animate: Bool = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16)
                .fill(Palette.surfaceRaised)
            switch kind {
            case .shortcut:
                VStack(spacing: 4) {
                    Capsule().fill(Palette.textSecondary).frame(width: 34, height: 10)
                    Image(systemName: "arrow.down")
                        .font(.system(size: 9, weight: .black))
                        .foregroundStyle(Palette.textSecondary)
                        .offset(y: animate ? 2 : -2)
                    Capsule().fill(Palette.signal).frame(width: 34, height: 10)
                }
            case .actionButton:
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(Palette.textSecondary, lineWidth: 2)
                        .frame(width: 28, height: 48)
                    Capsule()
                        .fill(Palette.signal)
                        .frame(width: 4, height: 10)
                        .offset(x: animate ? -3 : -5, y: -10)
                        .shadow(color: Palette.signal, radius: animate ? 6 : 0)
                }
            case .backTap:
                ZStack {
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(Palette.textSecondary, lineWidth: 2)
                        .frame(width: 30, height: 48)
                    Circle()
                        .stroke(Palette.text, lineWidth: 2)
                        .frame(width: animate ? 28 : 8)
                        .opacity(animate ? 0 : 1)
                }
            case .test:
                ConfidenceRingView(progress: animate ? 0.94 : 0.1, color: animate ? Palette.alarm : Palette.signal, lineWidth: 4) {
                    Image(systemName: "eye.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Palette.text)
                }
                .frame(width: 40, height: 40)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: kind != .backTap)) { animate = true }
        }
        .accessibilityHidden(true)
    }
}

