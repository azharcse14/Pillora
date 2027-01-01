import Foundation
import Testing
@testable import Domain

func at(_ iso: String) -> Date { try! Date(iso, strategy: .iso8601) }
func day(_ string: String) -> LocalDay { LocalDay(string)! }
func time(_ hour: Int, _ minute: Int = 0) -> TimeOfDay { TimeOfDay(hour: hour, minute: minute)! }

let dhaka = Calendar.doses(in: TimeZone(identifier: "Asia/Dhaka")!)
let newYork = Calendar.doses(in: TimeZone(identifier: "America/New_York")!)

func schedule(
    _ rule: ScheduleRule = .daily, id: UUID = UUID(), times: [TimeOfDay] = [time(8)],
    start: String = "2026-01-01", end: String? = nil,
    from: String = "2026-01-01T00:00:00+06:00", until: String? = nil
) -> DoseSchedule {
    DoseSchedule(
        medicationID: id, rule: rule, times: times, startDay: day(start), endDay: end.map(day),
        activeFrom: at(from), activeUntil: until.map(at))
}
