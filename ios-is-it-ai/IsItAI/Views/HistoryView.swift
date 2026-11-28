import SwiftUI

enum HistoryFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case real = "Real"
    case ai = "AI"
    case deepfake = "Deepfake"

    var id: String { rawValue }

    func matches(_ record: CheckRecord) -> Bool {
        switch self {
        case .all: true
        case .real: record.verdict == .real
        case .ai: record.verdict == .ai
        case .deepfake: record.verdict == .deepfake
        }
    }
}

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var filter: HistoryFilter = .all

    private var sections: [(day: Date, records: [CheckRecord])] {
        let calendar = Calendar.current
        let filtered = model.records.filter { filter.matches($0) }
        let grouped = Dictionary(grouping: filtered) { calendar.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { ($0, grouped[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 18, pinnedViews: []) {
                    Picker("Filter", selection: $filter) {
                        ForEach(HistoryFilter.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .sensoryFeedback(.selection, trigger: filter)

                    if sections.isEmpty {
                        ContentUnavailableView(
                            filter == .all ? "No checks yet" : "Nothing here",
                            systemImage: "eye.slash",
                            description: Text(filter == .all ? "Your verdicts will show up here." : "No \(filter.rawValue) verdicts yet.")
                        )
                        .padding(.top, 60)
                    }

                    ForEach(sections, id: \.day) { section in
                        VStack(spacing: 10) {
                            SectionLabel(text: dayTitle(section.day))
                            VStack(spacing: 0) {
                                ForEach(section.records) { record in
                                    NavigationLink(value: record) {
                                        RecordRow(record: record)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button("Delete", systemImage: "trash", role: .destructive) {
                                            model.delete(record)
                                        }
                                    }
                                    if record.id != section.records.last?.id {
                                        Divider().overlay(Palette.hairline).padding(.leading, 82)
                                    }
                                }
                            }
                            .glassCard()
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
                .animation(.snappy, value: filter)
            }
            .scrollIndicators(.hidden)
            .background(ScanlineBackground(tint: Palette.alarm))
            .navigationTitle("History")
            .navigationDestination(for: CheckRecord.self) { record in
                CheckDetailView(record: record)
            }
        }
    }

    private func dayTitle(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).month().day())
    }
}
