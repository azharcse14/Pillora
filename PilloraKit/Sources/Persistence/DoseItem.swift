import Domain
import Foundation

/// Ekta din-er ekta dose, UI-te dekhanor jonno.
public struct DoseItem: Identifiable {
    public let key: DoseKey
    public let date: Date
    public let amount: Double
    public let medication: Medication
    public let status: DoseStatus

    public var id: DoseKey { key }

    public static func items(
        on day: LocalDay, medications: [Medication], now: Date, calendar: Calendar
    ) -> [DoseItem] {
        items(from: day, through: day, medications: medications, now: now, calendar: calendar)[day] ?? []
    }

    /// Onek din ekshathe: log ar schedule ekbar-i pora hoy, tai mash ba bochhor-er history-teo cholbe.
    public static func items(
        from first: LocalDay, through last: LocalDay, medications: [Medication], now: Date, calendar: Calendar
    ) -> [LocalDay: [DoseItem]] {
        guard first <= last else { return [:] }
        let days = (0...first.days(until: last)).map { first.adding(days: $0) }
        let firstText = first.description, lastText = last.description
        var result: [DoseItem] = []

        for medication in medications {
            // `yyyy-MM-dd` text-er krom ar din-er krom ek, tai bochhor-er shob key parse korte hoy na.
            let logs = Dictionary(
                (medication.logs ?? []).compactMap { log -> (DoseKey, DoseLog)? in
                    guard let text = log.keyText else { return nil }
                    let day = text.dropFirst(37).prefix(10)
                    guard firstText <= day, day <= lastText else { return nil }
                    return DoseKey(text).map { ($0, log) }
                },
                uniquingKeysWith: { $0.actedAt > $1.actedAt ? $0 : $1 })
            let schedules = (medication.schedules ?? []).compactMap { try? $0.domain() }

            var items: [DoseKey: DoseItem] = [:]
            for occurrence in days.flatMap({ day in
                schedules.flatMap { $0.occurrences(on: day, calendar: calendar) }
            }) {
                let log = logs[occurrence.key]
                // Archive korar shomoy je dose baki chilo ta ar "miss" na. Tar ager miss history-te thake.
                if log == nil, let archivedAt = medication.archivedAt,
                    occurrence.date.addingTimeInterval(DoseStatus.dueWindow) > archivedAt
                { continue }
                items[occurrence.key] = DoseItem(
                    key: occurrence.key, date: occurrence.date, amount: log?.amount ?? occurrence.amount,
                    medication: medication,
                    status: DoseStatus(date: occurrence.date, log: log?.status, now: now))
            }
            // Dose kheye pore oi shomoy schedule theke bad dileo log-ta dekhate hobe.
            for (key, log) in logs where items[key] == nil {
                items[key] = DoseItem(
                    key: key,
                    date: key.time.date(on: key.day.noon(in: calendar), calendar: calendar) ?? log.actedAt,
                    amount: log.amount, medication: medication, status: .logged(log.status))
            }
            result += items.values
        }
        result.sort {
            ($0.date, $0.medication.name, $0.key.description) < ($1.date, $1.medication.name, $1.key.description)
        }
        return Dictionary(grouping: result, by: \.key.day)
    }
}
