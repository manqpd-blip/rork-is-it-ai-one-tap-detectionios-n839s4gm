import SwiftUI
import WidgetKit

nonisolated struct StatsEntry: TimelineEntry {
    let date: Date
    let total: Int
    let fakes: Int
    let last: CheckRecord?
}

nonisolated struct StatsProvider: TimelineProvider {
    func placeholder(in context: Context) -> StatsEntry {
        StatsEntry(date: .now, total: 24, fakes: 9, last: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (StatsEntry) -> Void) {
        completion(makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StatsEntry>) -> Void) {
        completion(Timeline(entries: [makeEntry()], policy: .after(.now.addingTimeInterval(3600))))
    }

    private func makeEntry() -> StatsEntry {
        let records = HistoryRepository.load()
        return StatsEntry(date: .now, total: records.count, fakes: records.filter { $0.verdict.isFake }.count, last: records.first)
    }
}

struct StatsWidgetView: View {
    let entry: StatsEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "eye.fill")
                    .font(.system(size: 12, weight: .bold))
                Text("IS IT AI?")
                    .font(.system(size: 11, weight: .bold).monospaced())
                    .kerning(1.5)
            }
            .foregroundStyle(Palette.textSecondary)
            Spacer(minLength: 0)
            Text("\(entry.fakes)")
                .font(.system(size: 44, weight: .black).monospacedDigit())
                .foregroundStyle(entry.fakes > 0 ? Palette.alarm : Palette.text)
            Text("fakes caught")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.text)
            if let last = entry.last {
                Text("Last: \(last.displayTag)")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(last.verdict.color)
            } else {
                Text("\(entry.total) checks")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct IsItAIWidget: Widget {
    let kind: String = "IsItAIWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StatsProvider()) { entry in
            StatsWidgetView(entry: entry)
                .containerBackground(Palette.canvas, for: .widget)
        }
        .configurationDisplayName("Fakes Caught")
        .description("How many AI fakes you've spotted.")
        .supportedFamilies([.systemSmall])
    }
}
