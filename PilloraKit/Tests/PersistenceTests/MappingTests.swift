import Domain
import Foundation
import SwiftData
import Testing
@testable import Persistence

@MainActor
struct MappingTests {
    private let context = ModelContext(try! Store.container(inMemory: true))

    private func medication() -> Medication {
        let medication = Medication(name: "Napa", strength: "500 mg", form: .tablet, notes: "", createdAt: .now)
        context.insert(medication)
        return medication
    }

    @Test(arguments: [ScheduleRule.daily, .weekdays([1, 7]), .everyNDays(3), .cycle(on: 21, off: 7)])
    func scheduleRoundTrips(rule: ScheduleRule) throws {
        let medication = medication()
        let original = DoseSchedule(
            medicationID: medication.id, rule: rule, times: [TimeOfDay(hour: 8, minute: 30)!], amount: 0.5,
            startDay: LocalDay("2026-06-10")!, endDay: LocalDay("2026-07-10"),
            activeFrom: Date(timeIntervalSince1970: 1_000), activeUntil: Date(timeIntervalSince1970: 2_000))
        context.insert(try ScheduleVersion(original, medication: medication))
        try context.save()

        let stored = try #require(try context.fetch(FetchDescriptor<ScheduleVersion>()).first)
        #expect(try stored.domain() == original)
    }

    @Test func corruptScheduleThrows() throws {
        let version = ScheduleVersion()
        context.insert(version)
        version.medication = medication()
        #expect(throws: CorruptScheduleError.self) { try version.domain() }
    }

    @Test func storeReopensFromDisk() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).store")
        func open() throws -> ModelContainer {
            try ModelContainer(
                for: Schema(versionedSchema: SchemaV1.self), migrationPlan: Store.Migrations.self,
                configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
        }
        do {
            let context = ModelContext(try open())
            context.insert(Medication(name: "Napa", strength: "", form: .drops, notes: "", createdAt: .now))
            try context.save()
        }
        let loaded = try ModelContext(try open()).fetch(FetchDescriptor<Medication>())
        #expect(loaded.map(\.name) == ["Napa"])
        #expect(loaded.first?.form == .drops)
    }

    @Test func dayItemsIncludeLogsRemovedFromSchedule() throws {
        let medication = medication()
        let calendar = Calendar.doses(in: .gmt)
        let day = LocalDay("2026-06-10")!
        func time(_ hour: Int) -> TimeOfDay { TimeOfDay(hour: hour, minute: 0)! }
        func key(_ hour: Int) -> DoseKey { DoseKey(medicationID: medication.id, day: day, time: time(hour)) }
        let schedule = DoseSchedule(
            medicationID: medication.id, rule: .daily, times: [time(8), time(20)], startDay: day,
            activeFrom: .distantPast)
        context.insert(try ScheduleVersion(schedule, medication: medication))
        context.insert(DoseLog(medication: medication, key: key(6), status: .taken, actedAt: .now, amount: 1))
        try context.save()

        let now = try Date("2026-06-10T08:30:00Z", strategy: .iso8601)
        let items = { DoseItem.items(on: day, medications: [medication], now: now, calendar: calendar) }
        #expect(items().map(\.key) == [key(6), key(8), key(20)])
        #expect(items().map(\.status) == [.logged(.taken), .due, .upcoming])

        medication.archivedAt = now
        #expect(items().map(\.key) == [key(6)])
    }
}
