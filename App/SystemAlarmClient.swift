import AlarmKit
import DesignSystem
import Foundation
import Reminders
import SwiftUI

struct SystemAlarmClient: AlarmClient {
    private struct Metadata: AlarmMetadata {}
    private var manager: AlarmManager { .shared }

    func authorization() -> AlarmAuthorization {
        switch manager.authorizationState {
        case .authorized: .allowed
        case .denied: .denied
        default: .notDetermined
        }
    }

    func requestAuthorization() async throws {
        try await Self.requestSystemAuthorization()
    }

    // `AlarmManager` Sendable na, tai async call gulo main actor-er baire.
    nonisolated private static func requestSystemAuthorization() async throws {
        _ = try await AlarmManager.shared.requestAuthorization()
    }

    func scheduled() throws -> [UUID] { try manager.alarms.map(\.id) }

    func schedule(_ request: AlarmRequest) async throws {
        try await Self.scheduleInSystem(request)
    }

    nonisolated private static func scheduleInSystem(_ request: AlarmRequest) async throws {
        // Title age-i user-er bhashay toiri.
        let title = LocalizedStringResource(stringLiteral: request.title)
        let taken = AlarmButton(text: "Taken", textColor: .white, systemImageName: "checkmark.circle.fill")
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = .init(title: title, secondaryButton: taken, secondaryButtonBehavior: .custom)
        } else {
            alert = .init(
                title: title,
                stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill"),
                secondaryButton: taken, secondaryButtonBehavior: .custom)
        }
        let attributes = AlarmAttributes<Metadata>(
            presentation: AlarmPresentation(alert: alert), tintColor: .brand)
        _ = try await AlarmManager.shared.schedule(
            id: request.id,
            configuration: .alarm(
                schedule: .fixed(request.date), attributes: attributes,
                secondaryIntent: TakeDoseIntent(keys: request.keys)))
    }

    func cancel(_ id: UUID) throws {
        if try manager.alarms.first(where: { $0.id == id })?.state == .alerting {
            try manager.stop(id: id)
        } else {
            try manager.cancel(id: id)
        }
    }
}
