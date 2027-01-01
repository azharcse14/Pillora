import Foundation

/// Ghorir shomoy, kono din ba time zone chara. "Shokal 8-ta" user jekhane ache shekhankar 8-ta.
public struct TimeOfDay: Hashable, Sendable, Comparable {
    public let hour: Int
    public let minute: Int

    public init?(hour: Int, minute: Int) {
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }

    /// DST-te shomoy-ta na thakle porer valid shomoy, duibar ashle prothom-ta.
    public func date(on day: Date, calendar: Calendar) -> Date? {
        calendar.date(
            bySettingHour: hour, minute: minute, second: 0, of: day,
            matchingPolicy: .nextTime, repeatedTimePolicy: .first
        )
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.hour, lhs.minute) < (rhs.hour, rhs.minute)
    }
}
