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

extension View {
    func saveErrorAlert(_ isPresented: Binding<Bool>) -> some View {
        alert(loc("Something went wrong"), isPresented: isPresented) {
            Button(loc("OK"), role: .cancel) {}
        } message: {
            Text(loc("Your change was not saved. Please try again."))
        }
    }
}
