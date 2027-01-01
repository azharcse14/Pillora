import Domain
import Foundation
import UserNotifications

public enum ReminderAuthorization: Sendable {
    case notDetermined, denied, allowed
}

/// iOS-e pathano notification, test-e tulona korar moto value.
public struct ReminderRequest: Hashable, Sendable {
    public let id: String
    public let kind: PlannedNotification.Kind
    public let date: Date
    public let keys: [DoseKey]
    public let title: String
    public let body: String
}

/// Shudhu test-e fake lagbe bole protocol.
@MainActor
public protocol NotificationClient {
    func authorization() async -> ReminderAuthorization
    func requestAuthorization() async throws -> Bool
    func pending() async -> [ReminderRequest]
    func add(_ request: ReminderRequest) async throws
    func removePending(ids: [String])
    func delivered() async -> [(id: String, keys: [DoseKey])]
    func removeDelivered(ids: [String])
}

public enum ReminderAction: String, Sendable {
    case taken, skip, snooze
}

public struct SystemNotificationClient: NotificationClient {
    static let category = "dose"
    private var center: UNUserNotificationCenter { .current() }

    public init() {
        center.setNotificationCategories([
            UNNotificationCategory(
                identifier: Self.category,
                actions: [
                    UNNotificationAction(
                        identifier: ReminderAction.taken.rawValue,
                        title: String(localized: "Taken", bundle: .module)),
                    UNNotificationAction(
                        identifier: ReminderAction.skip.rawValue,
                        title: String(localized: "Skip", bundle: .module)),
                    UNNotificationAction(
                        identifier: ReminderAction.snooze.rawValue,
                        title: String(localized: "Remind in 10 minutes", bundle: .module)),
                ],
                intentIdentifiers: [])
        ])
    }

    public func authorization() async -> ReminderAuthorization {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notDetermined
        case .denied: .denied
        default: .allowed
        }
    }

    public func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    public func pending() async -> [ReminderRequest] {
        await center.pendingNotificationRequests().map { request in
            // Ajana format hole `keys`/`date` mele na, tai porer sync-e muche notun kore boshe.
            ReminderRequest(
                id: request.identifier,
                kind: (request.content.userInfo["kind"] as? String)
                    .flatMap(PlannedNotification.Kind.init) ?? .runningOut,
                date: (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantPast,
                keys: doseKeys(in: request.content),
                title: request.content.title, body: request.content.body)
        }
    }

    public func add(_ request: ReminderRequest) async throws {
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = request.body
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.userInfo = ["kind": request.kind.rawValue, "keys": request.keys.map(\.description)]
        if !request.keys.isEmpty { content.categoryIdentifier = Self.category }
        // Time zone deya hoy na, tai user onno deshe geleo "shokal 8-ta" shekhankar 8-ta.
        let parts = Calendar.doses().dateComponents([.year, .month, .day, .hour, .minute, .second], from: request.date)
        try await center.add(
            UNNotificationRequest(
                identifier: request.id, content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
    }

    public func removePending(ids: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    public func delivered() async -> [(id: String, keys: [DoseKey])] {
        await center.deliveredNotifications().map { ($0.request.identifier, doseKeys(in: $0.request.content)) }
    }

    public func removeDelivered(ids: [String]) {
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }
}

func doseKeys(in content: UNNotificationContent) -> [DoseKey] {
    (content.userInfo["keys"] as? [String] ?? []).compactMap { DoseKey($0) }
}
