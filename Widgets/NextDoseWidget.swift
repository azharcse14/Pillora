import AppIntents
import DesignSystem
import Domain
import Persistence
import SwiftData
import SwiftUI
import WidgetKit

@main
struct PilloraWidgets: WidgetBundle {
    var body: some Widget { NextDoseWidget() }
}

struct NextDoseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextDose", provider: Provider()) { entry in
            NextDoseView(entry: entry)
                .tint(.brand)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Next dose")
        .description("See what is due and mark it as taken.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct Entry: TimelineEntry {
    let date: Date
    /// nil mane database pora jay nai, jemon install-er por app ekbar-o khola hoy ni.
    let summary: DaySummary?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, summary: DaySummary(open: [], missed: 0, hasDoses: false))
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (Entry) -> Void) {
        Task { @MainActor in completion(load().entries[0]) }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Entry>) -> Void) {
        Task { @MainActor in
            let (entries, next) = load()
            completion(Timeline(entries: entries, policy: .after(next)))
        }
    }

    @MainActor
    private func load() -> (entries: [Entry], next: Date) {
        let now = Date.now
        guard let container = try? Store.readOnlyContainer(),
            let result = try? DaySummary.timeline(context: container.mainContext, now: now, calendar: .doses())
        else { return ([Entry(date: now, summary: nil)], now.addingTimeInterval(60 * 60)) }
        return (result.entries.map { Entry(date: $0.date, summary: $0.summary) }, result.nextDay)
    }
}

struct NextDoseView: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry

    var body: some View {
        if let summary = entry.summary {
            if let first = summary.open.first {
                if family == .accessoryRectangular {
                    lockScreen(first, count: summary.open.count { $0.date == first.date })
                } else {
                    doses(summary)
                }
            } else {
                message(summary)
            }
        } else {
            Label("Open Pillora to start", systemImage: "pills")
                .font(.headline)
        }
    }

    /// Lock screen-e naam na: je keu dekhte pare.
    private func lockScreen(_ dose: DaySummary.Dose, count: Int) -> some View {
        VStack(alignment: .leading) {
            when(dose)
            Text("\(count) doses")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func doses(_ summary: DaySummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(summary.open.prefix(family == .systemSmall ? 1 : 2)) { dose in
                let layout =
                    family == .systemSmall
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout())
                layout {
                    VStack(alignment: .leading, spacing: 2) {
                        when(dose)
                        Text(dose.name)
                            .font(.headline)
                            .lineLimit(2)
                            .privacySensitive()
                    }
                    .accessibilityElement(children: .combine)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button(intent: TakeDoseIntent(keys: [dose.key])) {
                        Label("Taken", systemImage: "checkmark")
                    }
                    .accessibilityLabel(Text("Mark \(dose.name) as taken"))
                }
            }
            if summary.missed > 0 { missed(summary.missed) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private func when(_ dose: DaySummary.Dose) -> some View {
        let time = Text(dose.date, format: .dateTime.hour().minute())
        if dose.isDue {
            Label { Text("Due since \(time)") } icon: { Image(systemName: "bell.badge.fill") }
                .font(.caption.bold())
        } else {
            Label { time } icon: { Image(systemName: "clock") }
                .font(.caption)
        }
    }

    private func message(_ summary: DaySummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            // Miss thakle "shob shesh" bola bhul dharona debe.
            if summary.missed > 0 {
                missed(summary.missed)
                Text("No more doses today")
            } else if summary.hasDoses {
                Label("All done for today", systemImage: "checkmark.circle.fill").font(.headline)
            } else {
                Label("No doses today", systemImage: "calendar").font(.headline)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func missed(_ count: Int) -> some View {
        Label("\(count) missed today", systemImage: "exclamationmark.circle.fill")
            .font(.caption.bold())
    }
}
