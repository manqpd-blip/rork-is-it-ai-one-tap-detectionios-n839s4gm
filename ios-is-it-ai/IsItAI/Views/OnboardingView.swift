import SwiftUI

/// First-run guide: shown until the shortcut has fired once.
/// Asks for every permission iOS allows straight away, installs the shortcut, fires a practice run that
/// answers the Shortcuts prompts, assigns the trigger and finishes with a live test. Done steps are skipped.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    @State private var step: Step = UploadConsent.accepted ? .welcome : .consent
    @State private var allowPhase: AllowPhase = .idle
    @State private var didOpenShortcut: Bool = false
    @State private var settingsCountdown: Int?
    @State private var settingsCancelled: Bool = false
    @State private var didOpenSettings: Bool = false
    @State private var practiceStartedAt: Date?
    @State private var practiceFinished: Bool = false
    @State private var practiceError: String?
    @State private var testStartedAt: Date = .distantFuture

    enum Step: Int, CaseIterable {
        case consent, welcome, allow, shortcut, practice, trigger, test
    }

    enum AllowPhase: Int {
        case idle, notifications, liveActivities, done
    }

    private var permissions: PermissionCenter { model.permissions }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ZStack {
                switch step {
                case .consent: consentStep.transition(slide)
                case .welcome: welcome.transition(slide)
                case .allow: allowStep.transition(slide)
                case .shortcut: shortcutStep.transition(slide)
                case .practice: practiceStep.transition(slide)
                case .trigger: triggerStep.transition(slide)
                case .test: testStep.transition(slide)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 24)
        }
        .background(ScanlineBackground(tint: testPassed ? Palette.signal : Palette.text))
        .preferredColorScheme(.dark)
        .sensoryFeedback(.selection, trigger: step)
        .sensoryFeedback(.success, trigger: testPassed) { _, passed in passed }
        .task(id: step) { await enter(step) }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            model.reload()
            Task { await model.refreshPermissions() }
            if step == .shortcut, didOpenShortcut { advance(from: .shortcut) }
            if step == .trigger, didOpenSettings { advance(from: .trigger) }
            if step == .practice { checkPractice() }
        }
        .onChange(of: model.lastShortcutRunAt) { _, _ in
            if step == .practice { checkPractice() }
        }
    }

    private var testPassed: Bool {
        guard let last = model.lastShortcutRunAt else { return false }
        return last >= testStartedAt
    }

    private var slide: AnyTransition {
        .asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .leading).combined(with: .opacity)
        )
    }

    private func go(to newStep: Step) {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { step = newStep }
    }

    /// Whether a step has nothing left to do and can be skipped.
    private func isDone(_ candidate: Step) -> Bool {
        switch candidate {
        case .allow: permissions.notificationStatus != .notDetermined && permissions.hasRegisteredLiveActivities
        case .shortcut, .practice: model.hasUsedShortcut
        case .consent, .welcome, .trigger, .test: false
        }
    }

    private func advance(from current: Step) {
        var raw = current.rawValue + 1
        while let candidate = Step(rawValue: raw), candidate != .test, isDone(candidate) {
            raw += 1
        }
        go(to: Step(rawValue: raw) ?? .test)
    }

    /// Automatic work for each step: prompts, the shortcut countdown, the practice run.
    private func enter(_ entered: Step) async {
        switch entered {
        case .allow:
            await runAllow()
        case .consent:
            break
        case .welcome:
            // Starts on its own; the button is only for the impatient.
            try? await Task.sleep(for: .milliseconds(1800))
            if step == .welcome { advance(from: .welcome) }
        case .shortcut:
            // Straight into Apple's Add Shortcut screen, no tap needed. Without a ready-made link,
            // leave time to read the recipe first; the button opens Shortcuts.
            guard !didOpenShortcut, SetupState.hasReadyMadeLink else { return }
            try? await Task.sleep(for: .milliseconds(700))
            if step == .shortcut, !didOpenShortcut { openShortcut() }
        case .trigger:
            // Short countdown so there's time to read which shortcut to pick, then Settings opens itself.
            guard !didOpenSettings, !settingsCancelled else { return }
            try? await Task.sleep(for: .milliseconds(600))
            for remaining in stride(from: 3, through: 1, by: -1) {
                guard step == .trigger, !settingsCancelled else { return }
                withAnimation(.snappy) { settingsCountdown = remaining }
                try? await Task.sleep(for: .seconds(1))
            }
            guard step == .trigger, !settingsCancelled else { return }
            settingsCountdown = nil
            openTriggerSettings()
        case .practice:
            guard practiceStartedAt == nil else { return }
            try? await Task.sleep(for: .milliseconds(900))
            if step == .practice, practiceStartedAt == nil { startPractice() }
        case .test:
            testStartedAt = Date()
        }
    }

    private func openTriggerSettings() {
        didOpenSettings = true
        if permissions.hasActionButton {
            SystemSettings.openActionButton()
        } else {
            SystemSettings.openBackTap()
        }
    }

    /// Notifications, then Live Activities, one after another, then on to the shortcut.
    private func runAllow() async {
        guard allowPhase == .idle else { return }
        try? await Task.sleep(for: .milliseconds(700))
        withAnimation(.snappy) { allowPhase = .notifications }
        await permissions.requestNotifications()
        try? await Task.sleep(for: .milliseconds(350))
        withAnimation(.snappy) { allowPhase = .liveActivities }
        await permissions.registerLiveActivities()
        await model.refreshPermissions()
        withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { allowPhase = .done }
        try? await Task.sleep(for: .milliseconds(1100))
        if step == .allow { advance(from: .allow) }
    }

    private func openShortcut() {
        didOpenShortcut = true
        if let link = SetupState.shortcutICloudLink {
            openURL(link)
        } else if let url = SetupState.createShortcutURL {
            openURL(url)
        }
    }

    /// The practice run counts once the shortcut has reported back after it was fired.
    private func checkPractice() {
        guard let started = practiceStartedAt, !practiceFinished,
              let lastRun = model.lastShortcutRunAt, lastRun >= started.addingTimeInterval(-2) else { return }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { practiceFinished = true }
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            if step == .practice { advance(from: .practice) }
        }
    }

    private func startPractice() {
        guard let url = SetupState.runShortcutURL else { return }
        practiceError = nil
        practiceStartedAt = Date()
        openURL(url) { accepted in
            if !accepted {
                practiceError = "Couldn't open Shortcuts. Make sure \"\(SetupState.shortcutName)\" is added, then try again."
            }
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 14) {
            Button {
                if let previous = Step(rawValue: step.rawValue - 1) { go(to: previous) }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Palette.text)
                    .frame(width: 44, height: 44)
            }
            .opacity(step.rawValue <= Step.welcome.rawValue ? 0 : 1)
            .disabled(step.rawValue <= Step.welcome.rawValue)
            .accessibilityLabel("Back")

            HStack(spacing: 6) {
                ForEach(Step.allCases.dropFirst(), id: \.self) { item in
                    Capsule()
                        .fill(item.rawValue <= step.rawValue ? Palette.text : Palette.surfaceRaised)
                        .frame(height: 4)
                }
            }
            .animation(.snappy, value: step)

            Button("Skip") { model.finishOnboarding() }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.textSecondary)
                .frame(minWidth: 44, minHeight: 44)
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    // MARK: Steps

    /// App Review 5.1.1: name the recipient before the first upload. Skipped once accepted.
    private var consentStep: some View {
        ConsentView(
            onAccepted: { advance(from: .consent) },
            onDeclined: { model.finishOnboarding() }
        )
    }

    private var welcome: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 12)
            IslandDemoView()
                .frame(height: 150)
            Spacer(minLength: 24)
            VStack(alignment: .leading, spacing: 12) {
                Text("ONE PRESS.\nREAL OR FAKE.")
                    .font(.system(size: 44, weight: .black))
                    .foregroundStyle(Palette.text)
                    .lineSpacing(-4)
                    .minimumScaleFactor(0.7)
                Text("Press the Action Button on any post. Is it AI? screenshots it, checks only the photo or video, and drops the verdict into your Dynamic Island. You never leave the app you're in.")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 24)
            VStack(spacing: 10) {
                PrimaryButton(title: "Set it up · 30 sec", symbol: "arrow.right") { advance(from: .welcome) }
                Text("Starting automatically. Just say yes.")
                    .font(.system(size: 13, weight: .semibold).monospaced())
                    .foregroundStyle(Palette.textSecondary)
            }
            .padding(.bottom, 12)
        }
    }

    private var allowStep: some View {
        StepLayout(
            number: 1,
            title: allowPhase == .done ? "Allowed" : "Two quick yeses",
            detail: "iOS will ask twice. Tap **Allow** on both so a verdict always reaches you.",
            illustration: {
                VStack(spacing: 10) {
                    ChecklistRow(
                        symbol: "bell.badge.fill",
                        title: "Notifications",
                        subtitle: "Backup alert if the Dynamic Island is blocked",
                        state: rowState(active: allowPhase == .notifications, done: allowPhase.rawValue > AllowPhase.notifications.rawValue,
                                        ok: permissions.notificationsAllowed)
                    )
                    ChecklistRow(
                        symbol: "platter.filled.top.iphone",
                        title: "Live Activities",
                        subtitle: "So verdicts land in the Dynamic Island",
                        state: rowState(active: allowPhase == .liveActivities, done: allowPhase == .done,
                                        ok: permissions.liveActivitiesEnabled)
                    )
                }
                .frame(maxWidth: 340)
            }
        ) {
            if allowPhase == .done, !permissions.notificationsAllowed || !permissions.liveActivitiesEnabled {
                Button {
                    SystemSettings.openAppSettings()
                } label: {
                    Label("Something was declined. You can turn it on in Settings later", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.caution)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
            }
            PrimaryButton(title: allowPhase == .done ? "Next" : "Asking…", symbol: allowPhase == .done ? "arrow.right" : "hourglass") {
                advance(from: .allow)
            }
            .disabled(allowPhase != .done)
        }
    }

    private func rowState(active: Bool, done: Bool, ok: Bool) -> ChecklistRow.RowState {
        if done { return ok ? .done : .warning }
        return active ? .waiting : .idle
    }

    private var shortcutStep: some View {
        StepLayout(
            number: 2,
            title: SetupState.hasReadyMadeLink ? "Add the shortcut" : "Build the shortcut",
            detail: SetupState.hasReadyMadeLink
                ? "It takes the screenshot and hands it to Is it AI?. In Shortcuts, tap **Add Shortcut**, then come back here."
                : "It takes the screenshot and hands it to Is it AI?. Build it once in Shortcuts, then come back here.",
            illustration: {
                if SetupState.hasReadyMadeLink {
                    ShortcutCardIllustration()
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(SetupState.buildRecipe.enumerated()), id: \.offset) { index, line in
                            RecipeLine(number: index + 1, text: line)
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: 340, alignment: .leading)
                    .glassCard()
                }
            }
        ) {
            PrimaryButton(
                title: SetupState.hasReadyMadeLink
                    ? (didOpenShortcut ? "Open Add Shortcut again" : "Opening Shortcuts…")
                    : (didOpenShortcut ? "Open Shortcuts again" : "Open Shortcuts"),
                symbol: "plus.square.on.square"
            ) {
                openShortcut()
            }
            HStack(spacing: 0) {
                if let file = SetupState.bundledShortcutFile {
                    ShareLink(item: file) {
                        Text("Add from file")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                Button {
                    advance(from: .shortcut)
                } label: {
                    Text(didOpenShortcut ? "Done, next" : "Already added")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Palette.textSecondary)
        }
    }

    private var practiceStep: some View {
        let running = practiceStartedAt != nil && !practiceFinished
        return StepLayout(
            number: 3,
            title: practiceFinished ? "All allowed" : "Say yes to all",
            detail: practiceFinished
                ? "Every prompt is answered, so the shortcut now runs silently with no pop-ups."
                : "A practice run is starting. Tap **Always Allow** on every prompt, otherwise iOS will ask again on each press.",
            illustration: {
                PermissionChecklist(
                    isPracticeDone: practiceFinished,
                    isRunning: running,
                    liveActivitiesOn: model.liveActivitiesEnabled
                )
            }
        ) {
            if practiceFinished, !model.liveActivitiesEnabled {
                Button {
                    SystemSettings.openAppSettings()
                } label: {
                    Label("Live Activities are off. Turn them on so the Island can show verdicts", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.caution)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
            }
            if let practiceError {
                Text(practiceError)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.alarm)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if practiceFinished {
                PrimaryButton(title: "Next", symbol: "arrow.right") { advance(from: .practice) }
            } else {
                PrimaryButton(title: running ? "Run it again" : "Run practice check", symbol: "play.fill") {
                    startPractice()
                }
                Button {
                    advance(from: .practice)
                } label: {
                    Text("Skip practice")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
        }
    }

    @ViewBuilder
    private var triggerStep: some View {
        if permissions.hasActionButton {
            StepLayout(
                number: 4,
                title: "Put it on the Action Button",
                detail: "In Settings, swipe to **Shortcut**, tap **Choose a Shortcut**, and pick **\(SetupState.shortcutName)**.",
                illustration: { ActionButtonIllustration() }
            ) {
                triggerActions(title: "Open Action Button Settings", symbol: "button.vertical.left.press.fill")
            }
        } else {
            StepLayout(
                number: 4,
                title: "Set up Back Tap",
                detail: "No Action Button on this iPhone, so double-tap the back instead. Go to **Touch → Back Tap → Double Tap** and pick **\(SetupState.shortcutName)**.",
                illustration: { BackTapIllustration() }
            ) {
                triggerActions(title: "Open Back Tap Settings", symbol: "hand.tap.fill")
            }
        }
    }

    @ViewBuilder
    private func triggerActions(title: String, symbol: String) -> some View {
        if let settingsCountdown, !settingsCancelled {
            HStack(spacing: 10) {
                Text("Opening Settings in \(settingsCountdown)…")
                    .font(.system(size: 16, weight: .heavy).monospacedDigit())
                    .foregroundStyle(Palette.text)
                    .contentTransition(.numericText(countsDown: true))
                Spacer()
                Button("Not now") {
                    withAnimation(.snappy) { settingsCancelled = true }
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.textSecondary)
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 54)
            .glassCard(cornerRadius: 18)
        } else {
            PrimaryButton(title: title, symbol: symbol) { openTriggerSettings() }
        }
        Button {
            advance(from: .trigger)
        } label: {
            Text(didOpenSettings ? "Done, next" : "I'll do it later")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    private var testStep: some View {
        let ready = testPassed
        let trigger = permissions.hasActionButton ? "Press the **Action Button**" : "Double-tap the **back of your iPhone**"
        return StepLayout(
            number: 5,
            title: ready ? "You're all set" : "Try it right now",
            detail: ready
                ? "That's the whole thing. Open Instagram, TikTok or Safari and press on anything that looks too good to be true."
                : "\(trigger). The verdict drops in from the top in a few seconds.",
            illustration: { TestIllustration(isDone: ready) }
        ) {
            if !model.liveActivitiesEnabled {
                Button {
                    SystemSettings.openAppSettings()
                } label: {
                    Label("Turn on Live Activities so the Island can show verdicts", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.caution)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
            }
            if ready {
                PrimaryButton(title: "Start checking", symbol: "eye.fill") { model.finishOnboarding() }
            } else {
                WaitingPill()
                Button {
                    model.finishOnboarding()
                } label: {
                    Text("I'll try it later")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
        }
    }
}

/// Shared shape for each numbered step: illustration on top, copy, actions pinned at the bottom.
private struct StepLayout<Illustration: View, Actions: View>: View {
    let number: Int
    let title: String
    let detail: LocalizedStringKey
    @ViewBuilder let illustration: () -> Illustration
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 8)
            illustration()
                .frame(maxWidth: .infinity)
                .frame(height: 260)
            Spacer(minLength: 20)
            VStack(alignment: .leading, spacing: 10) {
                Text("STEP \(number) OF \(OnboardingView.Step.allCases.count - 2)")
                    .font(.system(size: 12, weight: .bold).monospaced())
                    .kerning(2)
                    .foregroundStyle(Palette.textSecondary)
                Text(title)
                    .font(.system(size: 34, weight: .black))
                    .foregroundStyle(Palette.text)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.opacity)
                Text(detail)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
                    .tint(Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 20)
            VStack(spacing: 6) {
                actions()
            }
            .padding(.bottom, 12)
        }
    }
}

/// A permission being asked: idle, waiting on the prompt, granted or declined.
private struct ChecklistRow: View {
    enum RowState { case idle, waiting, done, warning }

    let symbol: String
    let title: String
    let subtitle: String
    let state: RowState

    @State private var blink: Bool = false

    var body: some View {
        let tint: Color = state == .done ? Palette.signal : state == .warning ? Palette.caution : Palette.text
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.14), in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(Palette.text)
                Text(subtitle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Group {
                switch state {
                case .done:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.signal)
                        .transition(.scale.combined(with: .opacity))
                case .warning:
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Palette.caution)
                case .waiting:
                    Circle()
                        .strokeBorder(Palette.text, lineWidth: 2)
                        .frame(width: 22, height: 22)
                        .opacity(blink ? 0.25 : 1)
                case .idle:
                    Circle()
                        .strokeBorder(Palette.textSecondary.opacity(0.6), lineWidth: 2)
                        .frame(width: 22, height: 22)
                }
            }
            .font(.system(size: 24, weight: .bold))
            .frame(width: 28)
        }
        .padding(12)
        .glassCard(cornerRadius: 18, tint: state == .done ? Palette.signal : nil)
        .scaleEffect(state == .waiting ? 1.02 : 1)
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: state)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { blink = true }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Back of an iPhone with a double-tap ripple.
private struct BackTapIllustration: View {
    @State private var tap: Bool = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 34)
                .strokeBorder(Palette.textSecondary.opacity(0.6), lineWidth: 3)
                .frame(width: 140, height: 250)
                .overlay(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Palette.surfaceRaised)
                        .frame(width: 52, height: 52)
                        .padding(14)
                }
            ForEach(0..<2, id: \.self) { ring in
                Circle()
                    .stroke(Palette.signal, lineWidth: 2)
                    .frame(width: 18, height: 18)
                    .scaleEffect(tap ? 4 : 0.6)
                    .opacity(tap ? 0 : 0.9)
                    .animation(.easeOut(duration: 1.2).repeatForever(autoreverses: false).delay(Double(ring) * 0.22), value: tap)
            }
            Text("TAP TAP")
                .font(.system(size: 13, weight: .black).monospaced())
                .kerning(3)
                .foregroundStyle(Palette.signal)
                .offset(y: 70)
        }
        .frame(width: 170, height: 260)
        .onAppear { tap = true }
        .accessibilityHidden(true)
    }
}

// MARK: - Illustrations

/// A looping mini Dynamic Island that pops open with each verdict.
private struct IslandDemoView: View {
    @State private var index: Int = 0
    @State private var isExpanded: Bool = false

    private let verdicts: [Verdict] = [.ai, .real, .deepfake]

    var body: some View {
        let verdict = verdicts[index]
        VStack {
            ZStack {
                RoundedRectangle(cornerRadius: isExpanded ? 40 : 22)
                    .fill(Color.black)
                    .overlay {
                        RoundedRectangle(cornerRadius: isExpanded ? 40 : 22)
                            .strokeBorder(verdict.color.opacity(isExpanded ? 0.5 : 0), lineWidth: 1)
                    }
                    .shadow(color: verdict.color.opacity(isExpanded ? 0.45 : 0), radius: 26, y: 6)
                if isExpanded {
                    HStack(spacing: 14) {
                        ConfidenceRingView(progress: 1, color: verdict.color, lineWidth: 4.5) {
                            Image(systemName: verdict.symbol)
                                .font(.system(size: 16, weight: .black))
                                .foregroundStyle(verdict.color)
                        }
                        .frame(width: 50, height: 50)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(verdict.kicker)
                                .font(.system(size: 10, weight: .bold).monospaced())
                                .kerning(1.6)
                                .foregroundStyle(Palette.textSecondary)
                            Text(verdict.word)
                                .font(.system(size: 30, weight: .black))
                                .foregroundStyle(verdict.color)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        Spacer(minLength: 4)
                        VerdictStampView(text: verdict.stamp, color: verdict.color, fontSize: 13)
                    }
                    .padding(.horizontal, 18)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
                }
            }
            .frame(width: isExpanded ? 330 : 120, height: isExpanded ? 104 : 36)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(900))
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { isExpanded = true }
                try? await Task.sleep(for: .milliseconds(2200))
                withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) { isExpanded = false }
                try? await Task.sleep(for: .milliseconds(500))
                index = (index + 1) % verdicts.count
            }
        }
        .accessibilityHidden(true)
    }
}

/// A Shortcuts-style tile dropping into place.
private struct ShortcutCardIllustration: View {
    @State private var landed: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Image(systemName: "eye.fill")
                    .font(.system(size: 26, weight: .black))
                    .foregroundStyle(Palette.canvas)
                Spacer()
                Image(systemName: "ellipsis.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Palette.canvas.opacity(0.5))
            }
            Spacer(minLength: 0)
            Text(SetupState.shortcutName)
                .font(.system(size: 20, weight: .heavy))
                .foregroundStyle(Palette.canvas)
                .lineLimit(2)
            HStack(spacing: 6) {
                ActionChip(symbol: "camera.viewfinder", text: "Take Screenshot")
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .black))
                    .foregroundStyle(Palette.canvas.opacity(0.6))
                ActionChip(symbol: "checkmark.shield.fill", text: "Check")
            }
        }
        .padding(20)
        .frame(width: 240, height: 190)
        .background(Palette.text, in: .rect(cornerRadius: 30))
        .rotationEffect(.degrees(landed ? -4 : -14))
        .offset(y: landed ? 0 : -40)
        .opacity(landed ? 1 : 0)
        .shadow(color: .white.opacity(0.12), radius: 30, y: 10)
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.62).delay(0.15)) { landed = true }
        }
        .accessibilityHidden(true)
    }
}

private struct ActionChip: View {
    let symbol: String
    let text: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Palette.canvas)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Palette.canvas.opacity(0.1), in: .capsule)
    }
}

/// Side of an iPhone with the Action Button glowing and a "hold" pulse.
private struct ActionButtonIllustration: View {
    @State private var isPressed: Bool = false

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 34)
                .strokeBorder(Palette.textSecondary.opacity(0.6), lineWidth: 3)
                .frame(width: 140, height: 250)
                .overlay(alignment: .top) {
                    Capsule().fill(Palette.surfaceRaised).frame(width: 46, height: 14).padding(.top, 12)
                }
                .overlay {
                    VStack(spacing: 6) {
                        Text("HOLD")
                            .font(.system(size: 13, weight: .black).monospaced())
                            .kerning(3)
                            .foregroundStyle(isPressed ? Palette.signal : Palette.textSecondary)
                        Image(systemName: "arrow.left")
                            .font(.system(size: 18, weight: .black))
                            .foregroundStyle(isPressed ? Palette.signal : Palette.textSecondary)
                            .offset(x: isPressed ? -8 : 0)
                    }
                }
                .offset(x: 10)
            Capsule()
                .fill(Palette.signal)
                .frame(width: 7, height: 30)
                .shadow(color: Palette.signal, radius: isPressed ? 14 : 2)
                .offset(x: isPressed ? 9 : 4, y: -78)
            Circle()
                .stroke(Palette.signal, lineWidth: 2)
                .frame(width: isPressed ? 70 : 10, height: isPressed ? 70 : 10)
                .opacity(isPressed ? 0 : 0.9)
                .offset(x: isPressed ? -26 : 4, y: -78)
        }
        .frame(width: 170, height: 260)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { isPressed = true }
        }
        .accessibilityHidden(true)
    }
}

/// Pulsing radar while waiting for the first shortcut run; a green seal once it lands.
private struct TestIllustration: View {
    let isDone: Bool
    @State private var sweep: Bool = false

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { ring in
                Circle()
                    .stroke((isDone ? Palette.signal : Palette.text).opacity(0.5), lineWidth: 1.5)
                    .frame(width: 90, height: 90)
                    .scaleEffect(sweep ? 2.6 : 1)
                    .opacity(sweep ? 0 : 0.8)
                    .animation(.easeOut(duration: 2.2).repeatForever(autoreverses: false).delay(Double(ring) * 0.7), value: sweep)
            }
            ConfidenceRingView(progress: isDone ? 1 : 0.18, color: isDone ? Palette.signal : Palette.text, lineWidth: 6) {
                Image(systemName: isDone ? "checkmark" : "eye.fill")
                    .font(.system(size: 34, weight: .black))
                    .foregroundStyle(isDone ? Palette.signal : Palette.text)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: 110, height: 110)
            .animation(.spring(response: 0.6, dampingFraction: 0.7), value: isDone)
        }
        .onAppear { sweep = true }
        .accessibilityHidden(true)
    }
}

/// The one-time prompts a first shortcut run triggers, ticking green as they're answered.
private struct PermissionChecklist: View {
    let isPracticeDone: Bool
    let isRunning: Bool
    let liveActivitiesOn: Bool

    @State private var blink: Bool = false

    var body: some View {
        VStack(spacing: 10) {
            row(symbol: "camera.viewfinder", title: "Allow “Take Screenshot”", subtitle: "Tap Always Allow", isDone: isPracticeDone)
            row(symbol: "square.and.arrow.up", title: "Allow sharing with Is it AI?", subtitle: "Tap Always Allow", isDone: isPracticeDone)
            row(symbol: "platter.filled.top.iphone", title: "Live Activities", subtitle: liveActivitiesOn ? "Allowed" : "Turn on in Settings", isDone: isPracticeDone && liveActivitiesOn, isWarning: isPracticeDone && !liveActivitiesOn)
        }
        .frame(maxWidth: 340)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { blink = true }
        }
        .accessibilityElement(children: .combine)
    }

    private func row(symbol: String, title: String, subtitle: String, isDone: Bool, isWarning: Bool = false) -> some View {
        let tint: Color = isDone ? Palette.signal : isWarning ? Palette.caution : Palette.text
        return HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.14), in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(Palette.text)
                Text(subtitle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
            }
            Spacer(minLength: 4)
            Group {
                if isDone {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Palette.signal)
                        .transition(.scale.combined(with: .opacity))
                } else if isWarning {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(Palette.caution)
                } else {
                    Circle()
                        .strokeBorder(Palette.textSecondary, lineWidth: 2)
                        .frame(width: 22, height: 22)
                        .opacity(isRunning && blink ? 0.3 : 1)
                }
            }
            .font(.system(size: 24, weight: .bold))
            .frame(width: 28)
        }
        .padding(12)
        .glassCard(cornerRadius: 18, tint: isDone ? Palette.signal : nil)
    }
}

private struct WaitingPill: View {
    @State private var blink: Bool = false

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(Palette.caution)
                .frame(width: 8, height: 8)
                .opacity(blink ? 0.25 : 1)
            Text("Waiting for your first press…")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.text)
        }
        .frame(maxWidth: .infinity, minHeight: 54)
        .glassCard(cornerRadius: 18)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { blink = true }
        }
    }
}
