import Domain
import Foundation

enum ReminderText {
    static func make(
        for plan: PlannedNotification, names: [UUID: String], lowStock: [String], showNames: Bool
    ) -> (title: String, body: String) {
        if plan.kind == .runningOut {
            return (
                String(localized: "Open Pillora to keep your reminders", bundle: .module),
                String(localized: "Reminders will stop soon if the app is not opened.", bundle: .module)
            )
        }
        if plan.kind == .refill {
            return (
                String(localized: "Your medicine is running low", bundle: .module),
                showNames
                    ? lowStock.formatted(.list(type: .and))
                    : String(localized: "Open Pillora to see what to refill.", bundle: .module)
            )
        }
        let title =
            plan.kind == .reminder
            ? String(localized: "Time for your medicine", bundle: .module)
            : String(localized: "Your medicine is still waiting", bundle: .module)
        let known = plan.keys.compactMap { names[$0.medicationID] }.sorted()
        let body =
            showNames && !known.isEmpty
            ? known.formatted(.list(type: .and))
            : String(localized: "\(plan.keys.count) doses", bundle: .module)
        return (title, body)
    }
}
