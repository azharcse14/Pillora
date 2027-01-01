import Foundation

extension Calendar {
    /// Dose-er hishab shob shomoy Gregorian-e, device-er calendar jai hok.
    public static func doses(in timeZone: TimeZone = .autoupdatingCurrent) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}

/// Calendar-er ekta din, time zone chara.
public struct LocalDay: Hashable, Sendable, Comparable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    private static let utc = Calendar.doses(in: .gmt)

    public init(_ date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        year = parts.year!
        month = parts.month!
        day = parts.day!
    }

    /// `yyyy-MM-dd`. Je din nei (jemon 2026-02-30) ta nil.
    public init?(_ string: String) {
        let parts = string.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.count == 3, let year = parts[0], let month = parts[1], let day = parts[2],
            DateComponents(calendar: Self.utc, year: year, month: month, day: day).isValidDate
        else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    public var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    /// Dupur 12-ta: kono time zone-er DST bodole ei shomoy haray na.
    public func noon(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    public func adding(days: Int) -> LocalDay {
        LocalDay(Self.utc.date(byAdding: .day, value: days, to: noon(in: Self.utc))!, calendar: Self.utc)
    }

    public func days(until other: LocalDay) -> Int {
        Self.utc.dateComponents([.day], from: noon(in: Self.utc), to: other.noon(in: Self.utc)).day!
    }

    /// 1 = robibar ... 7 = shonibar
    public var weekday: Int { Self.utc.component(.weekday, from: noon(in: Self.utc)) }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}
