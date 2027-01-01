import AppIntents
import Domain
import Persistence
import Reminders
import SwiftData

struct NextDoseIntent: AppIntent {
    static let title: LocalizedStringResource = "Next dose"
    static let description = IntentDescription("Tells you which medicine is next today.")
    // Oshudh-er naam bole, tai lock thaka phone-e na.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Dependency private var container: ModelContainer

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let day = try DaySummary(context: container.mainContext, now: .now, calendar: .doses())
        guard let first = day.open.first else {
            return .result(
                dialog: day.missed > 0 ? "No more doses today. You missed \(day.missed)." : "No more doses today.")
        }
        let names = day.open.filter { $0.date == first.date }.map(\.name).formatted(.list(type: .and))
        let time = first.date.formatted(date: .omitted, time: .shortened)
        return .result(dialog: first.isDue ? "\(names) is due now, since \(time)." : "\(names) at \(time).")
    }
}

struct TakeDueDosesIntent: AppIntent {
    static let title: LocalizedStringResource = "Mark due doses as taken"
    static let description = IntentDescription("Marks every dose that is due now as taken, after you confirm.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Dependency private var container: ModelContainer
    @Dependency private var service: MedicationService

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let due = try DaySummary(context: container.mainContext, now: .now, calendar: .doses())
            .open.filter(\.isDue)
        guard !due.isEmpty else { return .result(dialog: "No dose is due right now.") }
        let names = due.map(\.name).formatted(.list(type: .and))
        // Bhul shune bhul dose log howa theke bachate.
        try await requestConfirmation(dialog: "Did you take \(names)?")
        try await service.log(due.map(\.key), as: .taken)
        return .result(dialog: "Done. \(names) marked as taken.")
    }
}

struct PilloraShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NextDoseIntent(),
            phrases: [
                "What's my next dose in \(.applicationName)",
                "Next medicine in \(.applicationName)",
            ],
            shortTitle: "Next dose", systemImageName: "pills")
        AppShortcut(
            intent: TakeDueDosesIntent(),
            phrases: [
                "I took my medicine in \(.applicationName)",
                "Mark my medicine as taken in \(.applicationName)",
            ],
            shortTitle: "Mark as taken", systemImageName: "checkmark.circle")
    }
}
