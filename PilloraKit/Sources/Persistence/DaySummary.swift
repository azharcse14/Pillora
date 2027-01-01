import Domain
import Foundation
import SwiftData

/// Widget ar Siri-r jonno ajker obostha. Model na, shadharon value, tai timeline-e rakha jay.
public struct DaySummary: Hashable, Sendable {
    public struct Dose: Hashable, Sendable, Identifiable {
        public let key: DoseKey
        public let name: String
        public let date: Date
        public let isDue: Bool
        /// WidgetKit id encode kore, tai text.
        public var id: String { key.description }
    }

    /// Ekhon khawar ba ajke shamne ache, shomoy-er krom-e.
    public let open: [Dose]
    public let missed: Int
    public let hasDoses: Bool

    public init(open: [Dose], missed: Int, hasDoses: Bool) {
        self.open = open
        self.missed = missed
        self.hasDoses = hasDoses
    }

    @MainActor
    public init(context: ModelContext, now: Date, calendar: Calendar) throws {
        self.init(
            items: DoseItem.items(
                on: LocalDay(now, calendar: calendar), medications: try context.fetch(FetchDescriptor<Medication>()),
                now: now, calendar: calendar))
    }

    init(items: [DoseItem]) {
        open = items.filter { $0.status == .due || $0.status == .upcoming }.map {
            Dose(key: $0.key, name: $0.medication.name, date: $0.date, isDue: $0.status == .due)
        }
        missed = items.count { $0.status == .missed }
        hasDoses = !items.isEmpty
    }

    /// Ekhon theke modhyorat porjonto je je muhurte chobi bodlay.
    @MainActor
    public static func timeline(
        context: ModelContext, now: Date, calendar: Calendar
    ) throws -> (entries: [(date: Date, summary: DaySummary)], nextDay: Date) {
        let medications = try context.fetch(FetchDescriptor<Medication>())
        let day = LocalDay(now, calendar: calendar)
        func items(_ date: Date) -> [DoseItem] {
            DoseItem.items(on: day, medications: medications, now: date, calendar: calendar)
        }
        let nextDay = calendar.startOfDay(for: day.adding(days: 1).noon(in: calendar))
        let changes = Set(items(now).flatMap { [$0.date, $0.date.addingTimeInterval(DoseStatus.dueWindow)] })
            .filter { $0 > now && $0 < nextDay }.sorted()
        return (([now] + changes).map { ($0, DaySummary(items: items($0))) }, nextDay)
    }
}
