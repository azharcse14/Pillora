import Domain
import Foundation

public enum HistoryExport {
    /// Shob history CSV-te, daktar-ke dekhanor jonno. Header ar status shob bhashay English, jate
    /// spreadsheet-e shohoje filter kora jay.
    public static func csv(medications: [Medication], now: Date, calendar: Calendar) -> Data {
        let today = LocalDay(now, calendar: calendar)
        let starts =
            medications.flatMap { ($0.schedules ?? []).map(\.activeFrom) + ($0.logs ?? []).map(\.actedAt) }
            .map { LocalDay($0, calendar: calendar) }
            + medications.flatMap { ($0.logs ?? []).compactMap(\.key?.day) }

        var rows: [(date: Date, fields: [String])] = []
        if let first = starts.min() {
            let items = DoseItem.items(
                from: first, through: today, medications: medications, now: now, calendar: calendar)
            for item in items.values.joined() {
                let log = item.medication.logs?.filter { $0.keyText == item.key.description }
                    .max { $0.actedAt < $1.actedAt }
                let status: String
                switch item.status {
                case .logged(let logged): status = logged.rawValue
                case .missed: status = "missed"
                case .due, .upcoming: continue
                }
                rows.append((item.date, [
                    item.key.day.description, item.key.time.description,
                    log?.medicationName ?? item.medication.name, log?.strength ?? item.medication.strength,
                    number(item.amount), status, log.map { stamp($0.actedAt, calendar) } ?? "",
                ]))
            }
        }
        for log in medications.flatMap({ $0.logs ?? [] }) where log.keyText == nil {
            rows.append((log.actedAt, [
                LocalDay(log.actedAt, calendar: calendar).description, "", log.medicationName, log.strength,
                number(log.amount), "taken as needed", stamp(log.actedAt, calendar),
            ]))
        }
        rows.sort { ($0.date, $0.fields[2]) < ($1.date, $1.fields[2]) }

        let header = ["Date", "Scheduled time", "Medicine", "Strength", "Amount", "Status", "Recorded at"]
        let lines = ([header] + rows.map(\.fields)).map { $0.map(escape).joined(separator: ",") }
        // BOM na thakle Excel-e Bangla naam bhange jay.
        return Data(("\u{FEFF}" + lines.joined(separator: "\r\n") + "\r\n").utf8)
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
