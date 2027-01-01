import Foundation

public struct Snooze: Hashable, Sendable {
    public let date: Date
    public let keys: [DoseKey]

    public init(date: Date, keys: [DoseKey]) {
        self.date = date
        self.keys = keys
    }
}

public struct PlannedNotification: Hashable, Sendable {
    public enum Kind: String, Sendable {
        case reminder, followUp, snooze
        /// "App kholo, noile reminder bondho hoye jabe"
        case runningOut
        /// Oshudh phuriye ashche
        case refill
    }

    public let kind: Kind
    public let date: Date
    public let keys: [DoseKey]

    public init(kind: Kind, date: Date, keys: [DoseKey]) {
        self.kind = kind
        self.date = date
        self.keys = keys
    }
}

public enum ReminderPlanner {
    /// iOS-er shima 64. `runningOut` ar `refill`-er jonno duita, baki kichu slot snooze-er jonno faka.
    public static let systemLimit = 64
    static let reminderBudget = 60
    static let reservedSlots = 2
    static let refillTime = TimeOfDay(hour: 10, minute: 0)!
    static let horizonDays = 366
    public static let followUpDelay: TimeInterval = 15 * 60
    public static let snoozeDelay: TimeInterval = 10 * 60

    /// AlarmKit-er shima Apple janay na, ar ghono alarm miss howar report ache. Tai olpo koyekta-i.
    /// Alarm notification-er bodole na, shathe: eta fail korleo reminder thake.
    static let alarmLimit = 16

    /// `upcoming` boshate hobe. `ringing` ekhon bajte pare, dose log na howa porjonto bondho kora jabe na.
    public static func alarms(
        schedules: [DoseSchedule], logged: Set<DoseKey>, now: Date, calendar: Calendar
    ) -> (upcoming: [PlannedNotification], ringing: [PlannedNotification]) {
        var all: [PlannedNotification] = []
        let firstDay = LocalDay(now, calendar: calendar).adding(days: -1)
        let ringingSince = now.addingTimeInterval(-DoseStatus.dueWindow)
        for offset in 0...horizonDays where all.filter({ $0.date > now }).count < alarmLimit {
            let open = schedules
                .flatMap { $0.occurrences(on: firstDay.adding(days: offset), calendar: calendar) }
                .filter { !logged.contains($0.key) && $0.date > ringingSince }
            for (date, group) in Dictionary(grouping: open, by: \.date) {
                let keys = Set(group.map(\.key)).sorted { $0.description < $1.description }
                all.append(.init(kind: .reminder, date: date, keys: keys))
            }
        }
        all.sort { $0.date < $1.date }
        return (Array(all.filter { $0.date > now }.prefix(alarmLimit)), all.filter { $0.date <= now })
    }

    public static func plan(
        schedules: [DoseSchedule], logged: Set<DoseKey>, snoozes: [Snooze] = [],
        followUps: Bool, refillNeeded: Bool = false, now: Date, calendar: Calendar
    ) -> [PlannedNotification] {
        // Eto beshi snooze bastobe hoy na, kintu shima kokhono parano jabe na.
        let activeSnoozes = snoozes
            .map { Snooze(date: $0.date, keys: $0.keys.filter { !logged.contains($0) }) }
            .filter { $0.date > now && !$0.keys.isEmpty }
            .sorted { $0.date < $1.date }
            .prefix(systemLimit - reservedSlots)
        let snoozedKeys = Set(activeSnoozes.flatMap(\.keys))
        let budget = min(reminderBudget, systemLimit - reservedSlots - activeSnoozes.count)

        var reminders: [PlannedNotification] = []
        // Gotokal theke, karon 23:50-er follow-up porer din-e pore.
        let firstDay = LocalDay(now, calendar: calendar).adding(days: -1)
        for offset in 0...horizonDays where reminders.count <= budget {
            let day = firstDay.adding(days: offset)
            let open = schedules
                .flatMap { $0.occurrences(on: day, calendar: calendar) }
                .filter { !logged.contains($0.key) }
            for (date, group) in Dictionary(grouping: open, by: \.date) {
                let keys = Set(group.map(\.key)).sorted { $0.description < $1.description }
                if date > now {
                    reminders.append(.init(kind: .reminder, date: date, keys: keys))
                }
                let waiting = keys.filter { !snoozedKeys.contains($0) }
                let followUpDate = date.addingTimeInterval(followUpDelay)
                if followUps, followUpDate > now, !waiting.isEmpty {
                    reminders.append(.init(kind: .followUp, date: followUpDate, keys: waiting))
                }
            }
        }
        reminders.sort { ($0.date, $0.kind.rawValue) < ($1.date, $1.kind.rawValue) }

        let kept = reminders.prefix(budget)
        var plan = activeSnoozes.map { PlannedNotification(kind: .snooze, date: $0.date, keys: $0.keys) } + kept
        if reminders.count > budget, let last = kept.last {
            let dayBefore = calendar.date(byAdding: .day, value: -1, to: last.date)!
            plan.append(.init(kind: .runningOut, date: dayBefore > now ? dayBefore : last.date, keys: []))
        }
        // Refill na kora porjonto din-e ekbar, porer shokal 10-tay.
        if refillNeeded {
            let today = LocalDay(now, calendar: calendar)
            let next = [today, today.adding(days: 1)]
                .compactMap { refillTime.date(on: $0.noon(in: calendar), calendar: calendar) }
                .first { $0 > now }
            if let next { plan.append(.init(kind: .refill, date: next, keys: [])) }
        }
        return plan.sorted { ($0.date, $0.kind.rawValue) < ($1.date, $1.kind.rawValue) }
    }
}
