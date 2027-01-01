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
        medications.flatMap { medication in
            let logs = Dictionary(
                (medication.logs ?? []).compactMap { log in log.key.map { ($0, log) } },
                uniquingKeysWith: { $0.actedAt > $1.actedAt ? $0 : $1 }
            ).filter { $0.key.day == day }

            var items: [DoseKey: DoseItem] = [:]
            for occurrence in (medication.schedules ?? []).compactMap({ try? $0.domain() })
                .flatMap({ $0.occurrences(on: day, calendar: calendar) })
            {
                let log = logs[occurrence.key]
                // Archive kora oshudh-er shudhu kheye fela dose dekhano hoy.
                guard log != nil || medication.archivedAt == nil else { continue }
                items[occurrence.key] = DoseItem(
                    key: occurrence.key, date: occurrence.date, amount: log?.amount ?? occurrence.amount,
                    medication: medication,
                    status: DoseStatus(date: occurrence.date, log: log?.status, now: now))
            }
            // Dose kheye pore oi shomoy schedule theke bad dileo log-ta dekhate hobe.
            for (key, log) in logs where items[key] == nil {
                items[key] = DoseItem(
                    key: key, date: key.time.date(on: day.noon(in: calendar), calendar: calendar) ?? log.actedAt,
                    amount: log.amount, medication: medication, status: .logged(log.status))
            }
            return Array(items.values)
        }
        .sorted { ($0.date, $0.medication.name, $0.key.description) < ($1.date, $1.medication.name, $1.key.description) }
    }
}
