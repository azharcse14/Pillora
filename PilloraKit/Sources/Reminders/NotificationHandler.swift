import Domain
import UserNotifications

/// App launch-er age `UNUserNotificationCenter.delegate`-e boshate hobe, noile background-e
/// "Taken" chaple action haray.
public final class NotificationHandler: NSObject, UNUserNotificationCenterDelegate {
    private let service: MedicationService

    public init(service: MedicationService) {
        self.service = service
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping @Sendable () -> Void
    ) {
        let action = ReminderAction(rawValue: response.actionIdentifier)
        let keys = doseKeys(in: response.notification.request.content)
        Task { @MainActor [service] in
            // Save na hole dose "baki" theke jay ar follow-up ashe, tai error gile fela nirapod.
            if let action { try? await service.handle(action, keys: keys) }
            completionHandler()
        }
    }
}
