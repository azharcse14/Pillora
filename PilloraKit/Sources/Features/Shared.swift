import DesignSystem
import Domain
import Foundation
import Persistence
import Reminders
import SwiftUI

/// Features-er shob text ei package-er catalog theke ashe.
func loc(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: .module)
}

extension TimeOfDay {
    /// DST nei emon ekta din, jate DatePicker-e shob shomoy paoa jay.
    var pickerDate: Date {
        let calendar = Calendar.doses()
        return date(on: LocalDay("2001-01-15")!.noon(in: calendar), calendar: calendar)!
    }

    init(_ date: Date) {
        let parts = Calendar.doses().dateComponents([.hour, .minute], from: date)
        self.init(hour: parts.hour!, minute: parts.minute!)!
    }

    var text: String { pickerDate.timeText }
}

extension Date {
    var timeText: String { formatted(date: .omitted, time: .shortened) }
}

/// Locale-er shoptaho je din theke shuru hoy shei krom-e, 1 = robibar.
var orderedWeekdays: [Int] {
    let first = Calendar.autoupdatingCurrent.firstWeekday
    return (0..<7).map { (first - 1 + $0) % 7 + 1 }
}

func weekdayName(_ day: Int, short: Bool = false) -> String {
    var calendar = Calendar.doses()
    calendar.locale = .autoupdatingCurrent
    return (short ? calendar.shortStandaloneWeekdaySymbols : calendar.standaloneWeekdaySymbols)[day - 1]
}

extension MedicationForm {
    var title: String {
        switch self {
        case .tablet: loc("Tablet")
        case .capsule: loc("Capsule")
        case .liquid: loc("Liquid")
        case .injection: loc("Injection")
        case .drops: loc("Drops")
        case .inhaler: loc("Inhaler")
        case .cream: loc("Cream")
        case .other: loc("Other")
        }
    }
}

extension Medication {
    var scheduleSummary: String {
        guard let version = currentSchedule else { return loc("As needed") }
        guard let schedule = try? version.domain() else { return loc("Schedule could not be read") }
        let rule =
            switch schedule.rule {
            case .daily: loc("Every day")
            case .weekdays(let days):
                orderedWeekdays.filter(days.contains).map { weekdayName($0, short: true) }
                    .formatted(.list(type: .and, width: .narrow))
            case .everyNDays(let n): loc("Every \(n) days")
            case .cycle(let on, let off): "\(loc("\(on) days on")), \(loc("\(off) off"))"
            }
        return "\(rule) · \(schedule.times.sorted().map(\.text).joined(separator: ", "))"
    }
}

/// Notun ba purono oshudh-er form kholar jonno.
struct EditorTarget: Identifiable {
    let id = UUID()
    var medication: Medication?
    var draft: MedicationDraft

    static var new: EditorTarget {
        EditorTarget(draft: MedicationDraft(schedule: .standard))
    }
}

extension ScheduleDraft {
    static var standard: ScheduleDraft {
        ScheduleDraft(
            times: [TimeOfDay(hour: 8, minute: 0)!], startDay: LocalDay(.now, calendar: .doses()))
    }
}

/// Number field-er jonno. Locale-er decimal separator lage, ar puro lekha porte na parle nil.
private var plainNumber: NumberFormatter {
    let formatter = NumberFormatter()
    formatter.locale = .autoupdatingCurrent
    formatter.numberStyle = .decimal
    // Grouping thakle "1,5"-er moto lekha bhul shonkha hoye jete pare.
    formatter.usesGroupingSeparator = false
    return formatter
}

func parseNumber(_ text: String) -> Double? {
    plainNumber.number(from: text.trimmingCharacters(in: .whitespaces))?.doubleValue
}

func fieldText(_ number: Double) -> String {
    plainNumber.string(from: number as NSNumber) ?? ""
}

extension Medication {
    /// Stock gona na hole nil. Rinattok hishab user-ke dekhano hoy na.
    var stockLeftText: String? {
        stockCount.map { loc("\(max(0, $0).formatted()) left") }
    }
}

extension DoseItem {
    var log: DoseLog? {
        medication.logs?.filter { $0.keyText == key.description }.max { $0.actedAt < $1.actedAt }
    }
}

struct AlarmDeniedWarning: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Label {
            Text(loc("Alarms are off. Allow them in Settings, or only the normal reminder will come."))
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
        Button(loc("Open settings")) {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
        .frame(minHeight: 44)
    }
}

/// Status shob shomoy icon ar lekha diye, shudhu rong diye na.
struct StatusLabel: View {
    let item: DoseItem

    var body: some View {
        let (text, icon, color): (String, String, Color) =
            switch item.status {
            case .upcoming: (loc("Upcoming"), "clock", .secondary)
            case .due: (loc("Due now"), "bell.badge.fill", .primary)
            case .missed: (loc("Missed"), "exclamationmark.circle.fill", .red)
            case .logged(.skipped): (loc("Skipped"), "forward.circle.fill", .secondary)
            case .logged(.taken):
                (item.log.map { loc("Taken at \($0.actedAt.timeText)") } ?? loc("Taken"), "checkmark.circle.fill", .brand)
            }
        Label(text, systemImage: icon).foregroundStyle(color)
    }
}

extension View {
    func saveErrorAlert(_ isPresented: Binding<Bool>) -> some View {
        alert(loc("Something went wrong"), isPresented: isPresented) {
            Button(loc("OK"), role: .cancel) {}
        } message: {
            Text(loc("Your change was not saved. Please try again."))
        }
    }
}
