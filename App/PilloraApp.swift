import AppIntents
import BackgroundTasks
import Features
import Persistence
import Reminders
import SwiftData
import SwiftUI
import WidgetKit

@main
struct PilloraApp: App {
    private static let refreshTask = "com.azharcse14.pillora.refresh"

    @Environment(\.scenePhase) private var scenePhase
    private let core: Core?

    init() {
        core = try? Core()
    }

    var body: some Scene {
        WindowGroup {
            if let core {
                RootView()
                    .environment(core.service)
                    .modelContainer(core.container)
                    .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
                        Task { await core.service.refresh() }
                    }
                    .onReceive(
                        NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)
                    ) { _ in
                        Task { await core.service.refresh() }
                    }
            } else {
                StoreErrorView()
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active: Task { await core?.service.refresh() }
            case .background: scheduleRefresh()
            default: break
            }
        }
        .backgroundTask(.appRefresh(Self.refreshTask)) {
            await scheduleRefresh()
            await core?.service.refresh()
        }
    }

    /// Best-effort: iOS kokhon chalabe tar guarantee nei, mul bhorsha app khola ar notification action.
    private func scheduleRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTask)
        request.earliestBeginDate = .now.addingTimeInterval(12 * 60 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }
}

@MainActor
private final class Core {
    let container: ModelContainer
    let service: MedicationService
    private let notifications: NotificationHandler

    init() throws {
        container = try Store.container()
        service = MedicationService(
            context: container.mainContext, client: SystemNotificationClient(), alarms: SystemAlarmClient(),
            didRefresh: { WidgetCenter.shared.reloadAllTimelines() })
        notifications = NotificationHandler(service: service)
        // Widget, alarm ar Siri background-e app chalu kore, tai ekhanei register.
        let (container, service) = (container, service)
        AppDependencyManager.shared.add(dependency: container)
        AppDependencyManager.shared.add(dependency: service)
    }
}
