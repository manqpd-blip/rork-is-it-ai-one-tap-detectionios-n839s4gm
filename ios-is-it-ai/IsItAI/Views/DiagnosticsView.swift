import SwiftUI

/// Stress test runner, Action Button press recorder and debug export.
struct DiagnosticsView: View {
    @Environment(AppModel.self) private var model

    @State private var presses: [PressEvent] = []
    @State private var reports: [StressReport] = []
    @State private var recorderOn: Bool = DiagnosticsLog.isRecorderEnabled
    @State private var exportFiles: [URL] = []
    @State private var showClearConfirm: Bool = false

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                stressSection
                recorderSection
                exportSection
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(ScanlineBackground(tint: Palette.text))
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: reload)
        .onReceive(NotificationCenter.default.publisher(for: .diagnosticsDidChange)) { _ in reload() }
        .onChange(of: recorderOn) { _, isOn in DiagnosticsLog.isRecorderEnabled = isOn }
        .confirmationDialog("Clear all diagnostics?", isPresented: $showClearConfirm, titleVisibility: .visible) {
            Button("Clear log", role: .destructive) {
                DiagnosticsLog.clear()
                model.stressTest.lastReport = nil
                reload()
            }
        } message: {
            Text("Removes recorded presses and stress test results. Your History isn't touched.")
        }
    }

    private func reload() {
        presses = DiagnosticsLog.loadPresses()
        reports = DiagnosticsLog.loadReports()
        exportFiles = DebugExport.makeFiles()
    }

    // MARK: Stress test

    private var stressSection: some View {
        @Bindable var runner = model.stressTest
        return VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Stress test")
            VStack(alignment: .leading, spacing: 14) {
                Text("Runs the full check → Dynamic Island pipeline back to back. Keep the app open while it runs: iOS only lets apps start Live Activities from the foreground, so leaving mid-test shows up as Island failures.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Picker("Runs", selection: $runner.runCount) {
                    ForEach(StressTestRunner.runOptions, id: \.self) { count in
                        Text("\(count) runs").tag(count)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(runner.isRunning)
                Picker("Mode", selection: $runner.mode) {
                    ForEach(StressMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(runner.isRunning)
                Text(runner.mode == .live
                     ? "Live sends the sample photo to the detector each run, using \(runner.runCount) checks. Results aren't saved to History."
                     : "Offline skips the detector and only tests the Island. Uses no checks.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(runner.mode == .live ? Palette.caution : Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if runner.isRunning || !runner.runs.isEmpty {
                    StressProgress(runner: runner)
                }
                if let error = runner.setupError {
                    Text(error)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.alarm)
                }
                if runner.isRunning {
                    SecondaryButton(title: "Stop", symbol: "stop.fill") { runner.stop() }
                } else {
                    PrimaryButton(title: "Start stress test", symbol: "bolt.horizontal.fill") { runner.start() }
                }
            }
            .padding(16)
            .glassCard()

            if let report = runner.lastReport, !runner.isRunning {
                StressSummary(report: report)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            if reports.count > (runner.lastReport == nil ? 0 : 1) {
                VStack(spacing: 0) {
                    ForEach(reports.dropFirst(runner.lastReport == nil ? 0 : 1)) { report in
                        PastReportRow(report: report)
                        if report.id != reports.last?.id {
                            Divider().overlay(Palette.hairline).padding(.leading, 14)
                        }
                    }
                }
                .glassCard()
            }
        }
        .animation(.snappy, value: runner.isRunning)
    }

    // MARK: Recorder

    private var recorderSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Action Button recorder")
            VStack(spacing: 0) {
                Toggle(isOn: $recorderOn) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Record every press")
                            .font(.system(size: 16, weight: .heavy))
                            .foregroundStyle(Palette.text)
                        Text("Timings, Island delivery and errors. Never the screenshot.")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Palette.textSecondary)
                    }
                }
                .tint(Palette.signal)
                .padding(16)
                if presses.isEmpty {
                    Divider().overlay(Palette.hairline)
                    VStack(spacing: 6) {
                        Image(systemName: "button.vertical.left.press")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(Palette.textSecondary)
                        Text("No presses yet")
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundStyle(Palette.text)
                        Text("Hold the Action Button anywhere, then come back here.")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Palette.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(24)
                }
            }
            .glassCard()

            if !presses.isEmpty {
                PressStats(presses: presses)
                LazyVStack(spacing: 0) {
                    ForEach(presses) { press in
                        PressRow(press: press, isLast: press.id == presses.last?.id)
                    }
                }
                .padding(.vertical, 6)
                .glassCard()
            }
        }
    }

    // MARK: Export

    private var exportSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Export")
            VStack(spacing: 10) {
                if exportFiles.isEmpty {
                    SecondaryButton(title: "Prepare debug report", symbol: "doc.badge.gearshape") { reload() }
                } else {
                    ShareLink(items: exportFiles) {
                        Label("Export debug", systemImage: "square.and.arrow.up")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Palette.canvas)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(Palette.text, in: .rect(cornerRadius: 18))
                    }
                    .buttonStyle(PressableStyle())
                }
                Text("Shares a readable report (.txt) and the raw data (.json): device, iOS, build, Island settings, stress tests and recorded presses. No images or keys.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(role: .destructive) {
                    showClearConfirm = true
                } label: {
                    Label("Clear log", systemImage: "trash")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.alarm)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            .padding(16)
            .glassCard()
        }
    }
}

// MARK: - Pieces

private func runColor(_ run: StressRun) -> Color {
    if !run.isSuccess { return Palette.alarm }
    return run.isSlow ? Palette.caution : Palette.signal
}

/// Live progress bar plus a bar per run, colored pass/slow/fail.
private struct StressProgress: View {
    let runner: StressTestRunner

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(runner.runs.count) / \(runner.requested)")
                    .font(.system(size: 22, weight: .black).monospacedDigit())
                    .foregroundStyle(Palette.text)
                    .contentTransition(.numericText(value: Double(runner.runs.count)))
                Spacer()
                if runner.isRunning {
                    ProgressView().tint(Palette.text)
                }
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.surfaceRaised)
                    Capsule()
                        .fill(Palette.text)
                        .frame(width: proxy.size.width * runner.progress)
                        .animation(.snappy, value: runner.progress)
                }
            }
            .frame(height: 6)
            RunBars(runs: runner.runs, capacity: runner.requested)
                .frame(height: 54)
        }
    }
}

/// Small bar chart of each run's time.
private struct RunBars: View {
    let runs: [StressRun]
    let capacity: Int

    var body: some View {
        let maxMs = max(runs.map(\.totalMs).max() ?? 1, 1)
        GeometryReader { proxy in
            let slots = max(capacity, runs.count, 1)
            let spacing: CGFloat = slots > 50 ? 1 : 2
            let width = max(1, (proxy.size.width - spacing * CGFloat(slots - 1)) / CGFloat(slots))
            HStack(alignment: .bottom, spacing: spacing) {
                ForEach(runs) { run in
                    RoundedRectangle(cornerRadius: min(2, width / 2))
                        .fill(runColor(run))
                        .frame(width: width, height: max(3, proxy.size.height * CGFloat(run.totalMs) / CGFloat(maxMs)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .accessibilityHidden(true)
    }
}

private struct StressSummary: View {
    let report: StressReport

    private var tint: Color {
        if report.successRate == 100 { return Palette.signal }
        return report.successRate >= 90 ? Palette.caution : Palette.alarm
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(report.successRate)%")
                    .font(.system(size: 46, weight: .black).monospacedDigit())
                    .foregroundStyle(tint)
                VStack(alignment: .leading, spacing: 0) {
                    Text("success")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(Palette.text)
                    Text("\(report.mode.title) · \(report.runs.count)/\(report.requested) runs\(report.wasStopped ? " · stopped" : "")")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                }
                Spacer()
            }
            RunBars(runs: report.runs, capacity: report.runs.count)
                .frame(height: 44)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                Metric(label: "Average", value: "\(report.averageMs) ms", color: Palette.text)
                Metric(label: "Slowest", value: "\(report.slowestMs) ms", color: report.slowestMs > StressReport.slowThresholdMs ? Palette.caution : Palette.text)
                Metric(label: "Island delivered", value: "\(report.islandDelivered)", color: Palette.signal)
                Metric(label: "Island failed", value: "\(report.islandFailed)", color: report.islandFailed > 0 ? Palette.alarm : Palette.textSecondary)
            }
            let failures = report.runs.filter { !$0.isSuccess }
            if !failures.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(failures.prefix(6)) { run in
                        Text("Run \(run.index): \(run.error ?? run.island.label)")
                            .font(.system(size: 12, weight: .semibold).monospaced())
                            .foregroundStyle(Palette.alarm)
                            .lineLimit(2)
                    }
                    if failures.count > 6 {
                        Text("+\(failures.count - 6) more in the export")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.textSecondary)
                    }
                }
            }
        }
        .padding(16)
        .glassCard(tint: tint)
    }
}

private struct Metric: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(size: 10, weight: .bold).monospaced())
                .kerning(1.2)
                .foregroundStyle(Palette.textSecondary)
            Text(value)
                .font(.system(size: 18, weight: .black).monospacedDigit())
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Palette.surfaceRaised, in: .rect(cornerRadius: 14))
    }
}

private struct PastReportRow: View {
    let report: StressReport

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(report.successRate == 100 ? Palette.signal : report.successRate >= 90 ? Palette.caution : Palette.alarm)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(report.successRate)% · \(report.mode.title) · \(report.runs.count) runs")
                    .font(.system(size: 14, weight: .heavy).monospacedDigit())
                    .foregroundStyle(Palette.text)
                Text(report.date, format: .dateTime.month().day().hour().minute())
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
            }
            Spacer()
            Text("avg \(report.averageMs) ms")
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(Palette.textSecondary)
        }
        .padding(14)
    }
}

private struct PressStats: View {
    let presses: [PressEvent]

    var body: some View {
        let real = presses.filter { $0.trigger == .actionButton }
        let delivered = real.filter { $0.island.isSuccess }.count
        let detector = real.compactMap(\.detectorMs)
        let avg = detector.isEmpty ? 0 : detector.reduce(0, +) / detector.count
        HStack(spacing: 10) {
            Metric(label: "Presses", value: "\(real.count)", color: Palette.text)
            Metric(label: "Island ok", value: real.isEmpty ? "—" : "\(Int((Double(delivered) / Double(real.count) * 100).rounded()))%", color: delivered == real.count ? Palette.signal : Palette.caution)
            Metric(label: "Detector", value: detector.isEmpty ? "—" : "\(avg) ms", color: Palette.text)
        }
    }
}

/// One press on the recorder timeline.
private struct PressRow: View {
    let press: PressEvent
    let isLast: Bool

    private var tint: Color {
        if !press.isSuccess { return Palette.alarm }
        return press.totalMs > StressReport.slowThresholdMs ? Palette.caution : Palette.signal
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Circle()
                    .fill(tint)
                    .frame(width: 10, height: 10)
                    .shadow(color: tint.opacity(0.7), radius: 4)
                    .padding(.top, 5)
                if !isLast {
                    Rectangle()
                        .fill(Palette.hairline)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 12)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(press.result)
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(Palette.text)
                    Text(press.trigger == .islandTest ? "TEST" : "PRESS")
                        .font(.system(size: 9, weight: .black).monospaced())
                        .kerning(1)
                        .foregroundStyle(Palette.textSecondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Palette.surfaceRaised, in: .capsule)
                    Spacer()
                    Text(press.date, format: .dateTime.hour().minute().second())
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Palette.textSecondary)
                }
                Text(press.timelineLine)
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(Palette.textSecondary)
                ForEach([press.cropLine, press.samplesLine, press.extrasLine].compactMap { $0 }, id: \.self) { line in
                    Text(line)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(2)
                }
                HStack(spacing: 6) {
                    Label(press.island.label, systemImage: press.island.isSuccess ? "checkmark.circle.fill" : (press.notificationFired == true ? "bell.badge.fill" : "xmark.octagon.fill"))
                        .foregroundStyle(press.island.isSuccess ? Palette.signal : (press.notificationFired == true ? Palette.caution : Palette.alarm))
                    if !press.liveActivitiesEnabled {
                        Text("· LA off").foregroundStyle(Palette.caution)
                    }
                    Text("· \(press.appState)").foregroundStyle(Palette.textSecondary)
                }
                .font(.system(size: 12, weight: .semibold))
                if let error = press.error {
                    Text(error)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.alarm)
                        .lineLimit(3)
                }
            }
            .padding(.bottom, 14)
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
    }
}
