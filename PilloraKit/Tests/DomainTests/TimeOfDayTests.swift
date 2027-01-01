import Foundation
import Testing
@testable import Domain

struct TimeOfDayTests {
    @Test(arguments: [(-1, 0), (24, 0), (8, -1), (8, 60)])
    func invalidTimeIsRejected(hour: Int, minute: Int) {
        #expect(TimeOfDay(hour: hour, minute: minute) == nil)
    }

    @Test func sortsByHourThenMinute() throws {
        let early = try #require(TimeOfDay(hour: 8, minute: 30))
        let late = try #require(TimeOfDay(hour: 9, minute: 0))
        #expect(early < late)
    }

    @Test(arguments: [
        // Shadharon din
        ("Asia/Dhaka", "2026-06-10T12:00:00+06:00", 8, 0, "2026-06-10T08:00:00+06:00"),
        // 02:30 nei, ghori 02:00 theke 03:00-e jay
        ("America/New_York", "2026-03-08T12:00:00-04:00", 2, 30, "2026-03-08T03:00:00-04:00"),
        // 01:30 duibar ashe, prothom-ta
        ("America/New_York", "2026-11-01T12:00:00-05:00", 1, 30, "2026-11-01T01:30:00-04:00"),
        // Modhyorat-i nei, ghori 00:00 theke 01:00-e jay
        ("Africa/Cairo", "2026-04-24T12:00:00+03:00", 0, 30, "2026-04-24T01:00:00+03:00"),
    ])
    func resolvesToLocalWallClock(zone: String, day: String, hour: Int, minute: Int, expected: String) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        let time = try #require(TimeOfDay(hour: hour, minute: minute))

        let result = time.date(on: try Date(day, strategy: .iso8601), calendar: calendar)

        #expect(result == (try Date(expected, strategy: .iso8601)))
    }
}
