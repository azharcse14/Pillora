import Foundation

public enum ScheduleRule: Hashable, Sendable, Codable {
    case daily
    /// 1 = robibar ... 7 = shonibar
    case weekdays(Set<Int>)
    case everyNDays(Int)
    case cycle(on: Int, off: Int)

    public var isValid: Bool {
        switch self {
        case .daily: true
        case .weekdays(let days): !days.isEmpty && days.allSatisfy { (1...7).contains($0) }
        case .everyNDays(let n): (1...365).contains(n)
        case .cycle(let on, let off): (1...365).contains(on) && (1...365).contains(off)
        }
    }

    func includes(_ day: LocalDay, anchor: LocalDay) -> Bool {
        let offset = anchor.days(until: day)
        guard offset >= 0, isValid else { return false }
        return switch self {
        case .daily: true
        case .weekdays(let days): days.contains(day.weekday)
        case .everyNDays(let n): offset % n == 0
        case .cycle(let on, let off): offset % (on + off) < on
        }
    }
}

/// Ekta dose-er sthayi porichoy. Schedule id nei: dose kheye pore schedule edit korleo
/// eki shomoyer dose abar "baki" dekhabe na.
public struct DoseKey: Hashable, Sendable, CustomStringConvertible {
    public let medicationID: UUID
    public let day: LocalDay
    public let time: TimeOfDay

    public init(medicationID: UUID, day: LocalDay, time: TimeOfDay) {
        self.medicationID = medicationID
        self.day = day
        self.time = time
    }

    public init?(_ string: String) {
        let parts = string.split(separator: "|")
        guard parts.count == 3, let id = UUID(uuidString: String(parts[0])),
            let day = LocalDay(String(parts[1]))
        else { return nil }
        let clock = parts[2].split(separator: ":").compactMap { Int($0) }
        guard clock.count == 2, let time = TimeOfDay(hour: clock[0], minute: clock[1]) else { return nil }
        self.init(medicationID: id, day: day, time: time)
    }

    public var description: String { "\(medicationID.uuidString)|\(day)|\(time)" }
}

public struct Occurrence: Hashable, Sendable {
    public let key: DoseKey
    public let date: Date
    public let amount: Double
}

/// Schedule-er ekta version. Edit korle purono-ta `activeUntil`-e shesh hoy, notun version shuru hoy.
public struct DoseSchedule: Hashable, Sendable {
    public let medicationID: UUID
    public let rule: ScheduleRule
    public let times: [TimeOfDay]
    public let amount: Double
    public let startDay: LocalDay
    public let endDay: LocalDay?
    public let activeFrom: Date
    public let activeUntil: Date?

    public init(
        medicationID: UUID, rule: ScheduleRule, times: [TimeOfDay], amount: Double = 1,
        startDay: LocalDay, endDay: LocalDay? = nil, activeFrom: Date, activeUntil: Date? = nil
    ) {
        self.medicationID = medicationID
        self.rule = rule
        self.times = times
        self.amount = amount
        self.startDay = startDay
        self.endDay = endDay
        self.activeFrom = activeFrom
        self.activeUntil = activeUntil
    }

    public func occurrences(on day: LocalDay, calendar: Calendar) -> [Occurrence] {
        guard rule.includes(day, anchor: startDay), endDay.map({ day <= $0 }) ?? true else { return [] }
        let noon = day.noon(in: calendar)
        return Set(times).sorted().compactMap { time in
            guard let date = time.date(on: noon, calendar: calendar),
                date >= activeFrom, activeUntil.map({ date < $0 }) ?? true
            else { return nil }
            return Occurrence(
                key: DoseKey(medicationID: medicationID, day: day, time: time), date: date, amount: amount)
        }
    }
}
