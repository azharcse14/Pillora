import Domain
import Foundation
import SwiftData
import Testing
@testable import Persistence

@MainActor
struct HistoryTests {
    private let context = ModelContext(try! Store.inMemoryContainer())
    private let calendar = Calendar.doses(in: .gmt)

    private func at(_ iso: String) -> Date { try! Date(iso, strategy: .iso8601) }
    private func day(_ n: Int) -> LocalDay { LocalDay("2026-06-01")!.adding(days: n - 1) }
    private func t(_ hour: Int) -> TimeOfDay { TimeOfDay(hour: hour, minute: 0)! }

    private func medication(_ name: String = "Napa") -> Medication {
        let m = Medication(name: name, strength: "500 mg", form: .tablet, notes: "", createdAt: at("2026-06-01T00:00:00Z"))
        context.insert(m)
        return m
    }
    private func version(_ m: Medication, hours: [Int], from: String, until: String? = nil) throws {
        context.insert(try ScheduleVersion(
            DoseSchedule(
                medicationID: m.id, rule: .daily, times: hours.map(t), startDay: day(1), activeFrom: at(from),
                activeUntil: until.map(at)),
            medication: m))
    }
    private func log(_ m: Medication, _ d: Int, _ hour: Int, _ status: LogStatus = .taken) {
        let key = DoseKey(medicationID: m.id, day: day(d), time: t(hour))
        context.insert(DoseLog(
            medication: m, key: key, status: status,
            actedAt: t(hour).date(on: day(d).noon(in: calendar), calendar: calendar)!, amount: 1))
    }
    private func items(_ m: Medication, now: String) -> [LocalDay: [DoseItem]] {
        DoseItem.items(from: day(1), through: day(30), medications: [m], now: at(now), calendar: calendar)
    }

    /// Phase 2-er mul shorto: schedule edit korle purono din bodlay na.
    @Test func editDoesNotRewriteThePast() throws {
        let m = medication()
        try version(m, hours: [8, 20], from: "2026-06-01T00:00:00Z", until: "2026-06-03T12:00:00Z")
        log(m, 1, 8)
        log(m, 1, 20, .skipped)
        try context.save()
        let before = items(m, now: "2026-06-03T11:59:00Z")

        try version(m, hours: [9], from: "2026-06-03T12:00:00Z")
        try context.save()
        let after = items(m, now: "2026-06-05T00:00:00Z")

        for d in 1...2 {
            #expect(after[day(d)]?.map(\.key) == before[day(d)]?.map(\.key))
            #expect(after[day(d)]?.map(\.status) == before[day(d)]?.map(\.status))
        }
        #expect(after[day(3)]?.map(\.key.time) == [t(8)])
        #expect(after[day(4)]?.map(\.key.time) == [t(9)])
        #expect(Adherence(after.values.joined().map(\.status)).taken == 1)
    }

    @Test func archivedMedicineKeepsEarlierMisses() throws {
        let m = medication()
        try version(m, hours: [8], from: "2026-06-01T00:00:00Z", until: "2026-06-03T09:00:00Z")
        m.archivedAt = at("2026-06-03T09:00:00Z")
        try context.save()
        // 3 tarikh-er dose archive-er shomoy "due" chilo, tai miss na.
        #expect(items(m, now: "2026-06-10T00:00:00Z").keys.sorted() == [day(1), day(2)])
    }

    @Test func csv() throws {
        let m = medication("=Napa, \"Extra\"")
        try version(m, hours: [8], from: "2026-06-01T00:00:00Z")
        log(m, 1, 8)
        context.insert(DoseLog(
            medication: m, key: nil, status: .taken, actedAt: at("2026-06-01T15:05:00Z"), amount: 0.5))
        try context.save()

        let data = HistoryExport.csv(medications: [m], now: at("2026-06-03T08:30:00Z"), calendar: calendar)
        let name = "\"'=Napa, \"\"Extra\"\"\""
        #expect(String(decoding: data, as: UTF8.self) == [
            "\u{FEFF}Date,Scheduled time,Medicine,Strength,Amount,Status,Recorded at",
            "2026-06-01,08:00,\(name),500 mg,1,taken,2026-06-01 08:00",
            "2026-06-01,,\(name),500 mg,0.5,taken as needed,2026-06-01 15:05",
            "2026-06-02,08:00,\(name),500 mg,1,missed,", "",
        ].joined(separator: "\r\n"))
    }

    @Test func emptyExportHasHeaderOnly() {
        let text = String(decoding: HistoryExport.csv(medications: [], now: .now, calendar: calendar), as: UTF8.self)
        #expect(text.split(separator: "\r\n").count == 1)
    }

    /// Ek bochhor, 5 oshudh, din-e 4 bar: history khulte atke jaoa jabe na.
    @Test func yearOfHistoryIsFast() throws {
        let all = try (0..<5).map { n in
            let m = medication("M\(n)")
            try version(m, hours: [6, 12, 18, 22], from: "2026-01-01T00:00:00Z")
            for d in 1...365 { for hour in [6, 12, 18] { log(m, d, hour) } }
            return m
        }
        try context.save()
        // Database theke load-er shomoy machine-er upor nirbhor kore, tai age load kore shudhu hishab mapa.
        _ = all.flatMap { $0.logs ?? [] }.map(\.actedAt)
        let clock = ContinuousClock()
        let elapsed = clock.measure {
            _ = DoseItem.items(
                from: day(330), through: day(360), medications: all, now: at("2027-06-01T00:00:00Z"), calendar: calendar)
        }
        #expect(elapsed < .seconds(2))
    }

    @Test func widgetTimelineChangesWhenDosesDo() throws {
        let m = medication()
        try version(m, hours: [8, 20], from: "2026-06-01T00:00:00Z")
        try context.save()
        let result = try DaySummary.timeline(context: context, now: at("2026-06-02T07:00:00Z"), calendar: calendar)
        #expect(result.entries.map(\.date) == [
            "2026-06-02T07:00:00Z", "2026-06-02T08:00:00Z", "2026-06-02T10:00:00Z", "2026-06-02T20:00:00Z",
            "2026-06-02T22:00:00Z",
        ].map(at))
        #expect(result.nextDay == at("2026-06-03T00:00:00Z"))
        #expect(result.entries.map { $0.summary.open.count } == [2, 2, 1, 1, 0])
        #expect(result.entries.map { $0.summary.missed } == [0, 0, 1, 1, 2])
        #expect(result.entries[1].summary.open.first?.isDue == true)
    }
}
