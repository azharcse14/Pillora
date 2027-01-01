import Foundation

/// Ghorir shomoy, kono din ba time zone chara. "Shokal 8-ta" user jekhane ache shekhankar 8-ta.
public struct TimeOfDay: Hashable, Sendable, Comparable, CustomStringConvertible {
    public let hour: Int
    public let minute: Int

    public init?(hour: Int, minute: Int) {
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }

    public init?(minuteOfDay: Int) {
        guard minuteOfDay >= 0 else { return nil }
        self.init(hour: minuteOfDay / 60, minute: minuteOfDay % 60)
    }

    public var minuteOfDay: Int { hour * 60 + minute }

    public var description: String { String(format: "%02d:%02d", hour, minute) }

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
