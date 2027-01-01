import AppIntents
import Domain
import Reminders

/// Widget ar alarm-er "Taken" button. `LiveActivityIntent` hole iOS eta app-er process-e chalay,
/// widget-er na: database-e shudhu app likhe, ar reminder-o shathe shathe update hoy.
struct TakeDoseIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Mark dose as taken"
    static let isDiscoverable = false

    @Parameter(title: "Doses") var keys: [String]
    @Dependency private var service: MedicationService

    init() {}

    init(keys: [DoseKey]) {
        self.keys = keys.map(\.description)
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        try await service.log(keys.compactMap { DoseKey($0) }, as: .taken)
        return .result()
    }
}
