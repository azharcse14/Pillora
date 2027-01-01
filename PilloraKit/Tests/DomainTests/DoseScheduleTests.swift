import Foundation
import Testing
@testable import Domain

struct DoseScheduleTests {
    private func days(_ schedule: DoseSchedule, from: String, count: Int) -> [String] {
        (0..<count).map { day(from).adding(days: $0) }
            .filter { !schedule.occurrences(on: $0, calendar: dhaka).isEmpty }
            .map(\.description)
    }

    @Test func everyOtherDayCrossesMonthAndLeapDay() {
        let s = schedule(.everyNDays(2), start: "2028-02-27", from: "2028-02-01T00:00:00+06:00")
        #expect(days(s, from: "2028-02-25", count: 8) == ["2028-02-27", "2028-02-29", "2028-03-02"])
    }

    @Test func everyNDaysCrossesYear() {
        let s = schedule(.everyNDays(3), start: "2026-12-30")
        #expect(days(s, from: "2026-12-29", count: 8) == ["2026-12-30", "2027-01-02", "2027-01-05"])
    }

    @Test func weekdays() {
        // 2026-06-07 robibar
        let s = schedule(.weekdays([1, 4]))
        #expect(days(s, from: "2026-06-07", count: 8) == ["2026-06-07", "2026-06-10", "2026-06-14"])
    }

    @Test func cycle() {
        let s = schedule(.cycle(on: 2, off: 3), start: "2026-06-01")
        #expect(days(s, from: "2026-05-31", count: 8) == ["2026-06-01", "2026-06-02", "2026-06-06", "2026-06-07"])
    }

    @Test func endDayIsIncluded() {
        let s = schedule(start: "2026-06-01", end: "2026-06-02")
        #expect(days(s, from: "2026-05-31", count: 5) == ["2026-06-01", "2026-06-02"])
    }

    @Test func invalidRulesNeverFire() {
        for rule in [ScheduleRule.everyNDays(0), .weekdays([]), .cycle(on: 0, off: 0)] {
            #expect(!rule.isValid)
            #expect(schedule(rule).occurrences(on: day("2026-06-01"), calendar: dhaka).isEmpty)
        }
    }

    @Test func editSplitsTheDayBetweenVersions() {
        let id = UUID()
        let old = schedule(id: id, times: [time(8), time(20)], until: "2026-06-10T12:00:00+06:00")
        let new = schedule(id: id, times: [time(8), time(21)], from: "2026-06-10T12:00:00+06:00")
        let keys = [old, new].flatMap { $0.occurrences(on: day("2026-06-10"), calendar: dhaka) }.map(\.key.time)
        #expect(keys == [time(8), time(21)])
    }

    @Test func wallClockFollowsTimeZone() {
        let s = schedule()
        #expect(s.occurrences(on: day("2026-06-10"), calendar: dhaka)[0].date == at("2026-06-10T08:00:00+06:00"))
        #expect(s.occurrences(on: day("2026-06-10"), calendar: newYork)[0].date == at("2026-06-10T08:00:00-04:00"))
    }

    @Test func keyRoundTripsAndRejectsGarbage() {
        let key = DoseKey(medicationID: UUID(), day: day("2026-06-10"), time: time(8, 5))
        #expect(DoseKey(key.description) == key)
        #expect(DoseKey("x|2026-06-10|08:05") == nil)
        #expect(DoseKey("\(UUID())|2026-02-30|08:05") == nil)
        #expect(DoseKey("\(UUID())|2026-02-20|25:00") == nil)
    }

    @Test func status() {
        let date = at("2026-06-10T08:00:00+06:00")
        #expect(DoseStatus(date: date, log: nil, now: date - 1) == .upcoming)
        #expect(DoseStatus(date: date, log: nil, now: date) == .due)
        #expect(DoseStatus(date: date, log: nil, now: date + DoseStatus.dueWindow) == .missed)
        #expect(DoseStatus(date: date, log: .taken, now: date - 1) == .logged(.taken))
    }

    @Test func adherenceIgnoresOpenDoses() {
        let a = Adherence([.logged(.taken), .logged(.taken), .logged(.skipped), .missed, .due, .upcoming])
        #expect(a.total == 4)
        #expect(a.rate == 0.5)
        #expect(Adherence([.due, .upcoming]).rate == nil)
    }
}
