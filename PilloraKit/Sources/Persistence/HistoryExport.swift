import Domain
import Foundation

public enum HistoryExport {
    /// Shob history CSV-te, daktar-ke dekhanor jonno. Header ar status shob bhashay English, jate
    /// spreadsheet-e shohoje filter kora jay.
    public static func csv(medications: [Medication], now: Date, calendar: Calendar) -> Data {
        let today = LocalDay(now, calendar: calendar)
        let logs: [DoseLog] = medications.flatMap { $0.logs ?? [] }
        var rows: [Row] = []

        if let first = firstDay(medications, logs: logs, calendar: calendar) {
            let days = DoseItem.items(
                from: first, through: today, medications: medications, now: now, calendar: calendar)
            for items in days.values {
                for item in items {
                    if let row = row(for: item, calendar: calendar) { rows.append(row) }
                }
            }
        }
        for log in logs where log.keyText == nil {
            let day = LocalDay(log.actedAt, calendar: calendar)
            rows.append(
                Row(
                    date: log.actedAt, day: day.description, time: "", medicine: log.medicationName,
                    strength: log.strength, amount: log.amount, status: "taken as needed",
                    recorded: stamp(log.actedAt, calendar)))
        }
        rows.sort { ($0.date, $0.medicine) < ($1.date, $1.medicine) }

        let header = ["Date", "Scheduled time", "Medicine", "Strength", "Amount", "Status", "Recorded at"]
        var lines: [String] = [header.joined(separator: ",")]
        for row in rows { lines.append(row.fields.map(escape).joined(separator: ",")) }
        // BOM na thakle Excel-e Bangla naam bhange jay.
        return Data(("\u{FEFF}" + lines.joined(separator: "\r\n") + "\r\n").utf8)
    }

    private struct Row {
        let date: Date
        let day: String
        let time: String
        let medicine: String
        let strength: String
        let amount: Double
        let status: String
        let recorded: String

        var fields: [String] { [day, time, medicine, strength, number(amount), status, recorded] }
    }

    private static func firstDay(_ medications: [Medication], logs: [DoseLog], calendar: Calendar) -> LocalDay? {
        var days: [LocalDay] = []
        for medication in medications {
            for version in medication.schedules ?? [] {
                days.append(LocalDay(version.activeFrom, calendar: calendar))
            }
        }
        for log in logs {
            days.append(log.key?.day ?? LocalDay(log.actedAt, calendar: calendar))
        }
        return days.min()
    }

    private static func row(for item: DoseItem, calendar: Calendar) -> Row? {
        let status: String
        switch item.status {
        case .logged(let logged): status = logged.rawValue
        case .missed: status = "missed"
        case .due, .upcoming: return nil
        }
        let text = item.key.description
        let log = item.medication.logs?.filter { $0.keyText == text }.max { $0.actedAt < $1.actedAt }
        return Row(
            date: item.date, day: item.key.day.description, time: item.key.time.description,
            medicine: log?.medicationName ?? item.medication.name,
            strength: log?.strength ?? item.medication.strength, amount: item.amount, status: status,
            recorded: log.map { stamp($0.actedAt, calendar) } ?? "")
    }

    private static func stamp(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return "\(LocalDay(date, calendar: calendar)) \(TimeOfDay(hour: parts.hour!, minute: parts.minute!)!)"
    }

    private static func number(_ value: Double) -> String {
        value == value.rounded() ? String(format: "%.0f", value) : String(value)
    }

    private static func escape(_ field: String) -> String {
        // `=`, `+`, `-`, `@` diye shuru hole spreadsheet formula bhebe chalay.
        let safe = field.first.map { "=+-@".contains($0) } == true ? "'" + field : field
        guard safe.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return safe }
        return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
