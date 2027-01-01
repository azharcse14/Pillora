import Domain
import Foundation
import Persistence
import SwiftData
import Testing
@testable import Reminders

@MainActor
final class FakeClient: NotificationClient {
    var status = ReminderAuthorization.allowed
    var requests: [String: ReminderRequest] = [:]
    var shown: [(id: String, keys: [DoseKey])] = []
    var addCount = 0
    var addError: (any Error)?

    func authorization() async -> ReminderAuthorization { status }
    func requestAuthorization() async throws -> Bool { status = .allowed; return true }
    func pending() async -> [ReminderRequest] { await Task.yield(); return Array(requests.values) }
    func add(_ request: ReminderRequest) async throws {
        await Task.yield()
        if let addError { throw addError }
        addCount += 1
        requests[request.id] = request
    }
    func removePending(ids: [String]) { ids.forEach { requests[$0] = nil } }
    func delivered() async -> [(id: String, keys: [DoseKey])] { shown }
    func removeDelivered(ids: [String]) { shown.removeAll { ids.contains($0.id) } }

    var sorted: [ReminderRequest] { requests.values.sorted { $0.date < $1.date } }
}

@MainActor
final class FakeAlarms: AlarmClient {
    var status = AlarmAuthorization.allowed
    var requests: [UUID: AlarmRequest] = [:]
    var error: (any Error)?

    func authorization() -> AlarmAuthorization { status }
    func requestAuthorization() async throws { status = .allowed }
    func scheduled() throws -> [UUID] { Array(requests.keys) }
    func schedule(_ request: AlarmRequest) async throws {
        if let error { throw error }
        requests[request.id] = request
    }
    func cancel(_ id: UUID) throws { requests[id] = nil }
    var sorted: [AlarmRequest] { requests.values.sorted { $0.date < $1.date } }
}

@MainActor
struct MedicationServiceTests {
    /// Ashol ghorir moto protibar porle ektu egoy.
    final class Clock {
        var now = try! Date("2026-06-10T07:00:00+06:00", strategy: .iso8601)
        func read() -> Date {
            now += 0.001
            return now
        }
    }

    let clock = Clock()
    let client = FakeClient()
    let alarms = FakeAlarms()
    let context: ModelContext
    let service: MedicationService
    let defaults: UserDefaults
    let calendar = Calendar.doses(in: TimeZone(identifier: "Asia/Dhaka")!)
    let today = LocalDay("2026-06-10")!

    init() throws {
        context = ModelContext(try Store.inMemoryContainer())
        defaults = UserDefaults(suiteName: UUID().uuidString)!
        service = MedicationService(
            context: context, client: client, alarms: alarms, defaults: defaults, now: { [clock] in clock.read() },
            calendar: { [calendar] in calendar })
    }

    private func t(_ hour: Int) -> TimeOfDay { TimeOfDay(hour: hour, minute: 0)! }
    private func draft(_ name: String = "Napa", hours: [Int] = [8]) -> MedicationDraft {
        MedicationDraft(name: name, schedule: ScheduleDraft(times: hours.map(t), startDay: today))
    }
    private func key(_ m: Medication, _ hour: Int) -> DoseKey { DoseKey(medicationID: m.id, day: today, time: t(hour)) }
    private func logs() throws -> [DoseLog] { try context.fetch(FetchDescriptor<DoseLog>()) }
    private func date(_ iso: String) throws -> Date { try Date(iso, strategy: .iso8601) }

    @Test func addingSchedulesReminders() async throws {
        try await service.add(draft())
        #expect(client.sorted.first?.date == (try date("2026-06-10T08:00:00+06:00")))
        #expect(client.requests.count <= 64)
        #expect(!service.reminderSyncFailed)
    }

    @Test func refreshWithoutChangesAddsNothing() async throws {
        try await service.add(draft())
        let before = client.addCount
        await service.refresh()
        #expect(client.addCount == before)
    }

    @Test func invalidDraftIsRejected() async throws {
        await #expect(throws: MedicationService.InvalidDraft.self) { _ = try await service.add(draft("  ")) }
        await #expect(throws: MedicationService.InvalidDraft.self) { _ = try await service.add(draft(hours: [])) }
        #expect(try context.fetch(FetchDescriptor<Medication>()).isEmpty)
    }

    @Test func takenTwiceIsOneLog() async throws {
        let m = try await service.add(draft())
        try await service.handle(.taken, keys: [key(m, 8)])
        try await service.log([key(m, 8)], as: .taken)
        #expect(try logs().count == 1)
        #expect(!client.requests.values.contains { $0.keys.contains(key(m, 8)) })
    }

    @Test func undoBringsReminderBack() async throws {
        let m = try await service.add(draft())
        try await service.log([key(m, 8)], as: .taken)
        try await service.undo(key(m, 8))
        #expect(try logs().isEmpty)
        #expect(client.sorted.first?.keys == [key(m, 8)])
    }

    @Test func loggingClearsDeliveredNotification() async throws {
        let m = try await service.add(draft())
        let other = try await service.add(draft("Ace"))
        client.shown = [("a", [key(m, 8)]), ("b", [key(m, 8), key(other, 8)])]
        try await service.log([key(m, 8)], as: .skipped)
        #expect(client.shown.map(\.id) == ["b"])
    }

    @Test func snoozeSurvivesRefreshUntilTaken() async throws {
        let m = try await service.add(draft())
        clock.now = try date("2026-06-10T08:02:00+06:00")
        try await service.handle(.snooze, keys: [key(m, 8)])
        await service.refresh()
        #expect(client.sorted.first?.kind == .snooze)
        #expect(client.sorted.first?.date == (try date("2026-06-10T08:12:00+06:00")))
        try await service.log([key(m, 8)], as: .taken)
        #expect(!client.requests.values.contains { $0.kind == .snooze })
    }

    @Test func editKeepsHistoryAndTakenDose() async throws {
        let m = try await service.add(draft(hours: [8, 20]))
        try await service.log([key(m, 8)], as: .taken)
        try await service.update(m, with: draft(hours: [8, 21]))
        #expect(m.schedules?.count == 2)
        #expect(client.sorted.first { $0.kind == .reminder }?.keys == [key(m, 21)])
        #expect(!client.requests.values.contains { $0.keys.contains(key(m, 20)) })
    }

    @Test func renameDoesNotCreateVersion() async throws {
        let m = try await service.add(draft())
        try await service.update(m, with: draft("Ace"))
        #expect(m.name == "Ace")
        #expect(m.schedules?.count == 1)
    }

    @Test func archiveStopsAndRestoreResumes() async throws {
        let m = try await service.add(draft())
        try await service.archive(m)
        #expect(client.requests.isEmpty)
        #expect(m.currentSchedule == nil)
        clock.now += 60
        try await service.restore(m)
        #expect(client.sorted.first?.keys == [key(m, 8)])
    }

    @Test func namesAreHiddenUnlessEnabled() async throws {
        try await service.add(draft())
        #expect(!client.requests.values.contains { ($0.title + $0.body).contains("Napa") })
        defaults.set(true, forKey: ReminderDefaults.showNames)
        await service.refresh()
        #expect(client.sorted.first?.body == "Napa")
    }

    @Test func failureIsReportedAndRecovers() async throws {
        client.addError = CocoaError(.featureUnsupported)
        try await service.add(draft())
        #expect(service.reminderSyncFailed)
        client.addError = nil
        await service.refresh()
        #expect(!service.reminderSyncFailed)
        #expect(!client.requests.isEmpty)
    }

    @Test func overlappingRefreshesEndWithLatestState() async throws {
        let m = try await service.add(draft())
        let dose = key(m, 8)
        async let a: Void = service.refresh()
        async let b: Void = service.log([dose], as: .taken)
        async let c: Void = service.refresh()
        _ = try await (a, b, c)
        #expect(!client.requests.values.contains { $0.keys.contains(dose) })
    }

    @Test func remindersStartOncePermissionIsGiven() async throws {
        client.status = .denied
        try await service.add(draft())
        #expect(client.requests.isEmpty)
        #expect(service.authorization == .denied)
        await service.requestAuthorization()
        #expect(!client.requests.isEmpty)
    }

    /// Edit korar por identifier harale ek-i oshudh Health theke abar ana jeto.
    @Test func healthIDSurvivesEditing() async throws {
        var draft = MedicationDraft(name: "Napa", schedule: nil)
        draft.healthID = Data([1, 2])
        let m = try await service.add(draft)
        var edited = try MedicationDraft(m)
        edited.name = "Napa Extra"
        try await service.update(m, with: edited)
        #expect(m.healthID == Data([1, 2]))
    }

    @Test func asNeededHasNoReminder() async throws {
        let m = try await service.add(MedicationDraft(name: "Antacid", schedule: nil))
        try await service.logAsNeeded(m)
        #expect(client.requests.isEmpty)
        #expect(try logs().first?.key == nil)
    }

    @Test func deleteEverythingClearsAll() async throws {
        let m = try await service.add(draft())
        try await service.log([key(m, 8)], as: .taken)
        client.shown = [("old", [key(m, 20)])]
        try await service.deleteEverything()
        #expect(client.shown.isEmpty)
        #expect(client.requests.isEmpty)
        #expect(try logs().isEmpty)
    }

    private func stocked(_ count: Double, threshold: Double = 5) -> MedicationDraft {
        var draft = draft()
        draft.stock = StockDraft(count: count, threshold: threshold)
        return draft
    }

    @Test func stockFollowsTakenSkippedAndUndo() async throws {
        let m = try await service.add(stocked(10))
        try await service.log([key(m, 8)], as: .taken)
        try await service.log([key(m, 8)], as: .taken)
        #expect(m.stockCount == 9)
        try await service.log([key(m, 8)], as: .skipped)
        #expect(m.stockCount == 10)
        try await service.log([key(m, 8)], as: .taken)
        try await service.undo(key(m, 8))
        #expect(m.stockCount == 10)
        try await service.logAsNeeded(m, amount: 0.5)
        #expect(m.stockCount == 9.5)
        try await service.delete(try #require(try logs().first))
        #expect(m.stockCount == 10)
    }

    @Test func undoOfDoseTakenBeforeCountingDoesNotAddStock() async throws {
        let m = try await service.add(draft())
        try await service.log([key(m, 8)], as: .taken)
        try await service.update(m, with: stocked(10))
        try await service.undo(key(m, 8))
        #expect(m.stockCount == 10)
    }

    @Test func lowStockRemindsUntilRefilled() async throws {
        let m = try await service.add(stocked(6))
        #expect(!client.requests.values.contains { $0.kind == .refill })
        try await service.log([key(m, 8)], as: .taken)
        let refill = try #require(client.requests.values.first { $0.kind == .refill })
        #expect(!(refill.title + refill.body).contains("Napa"))
        try await service.refill(m, adding: 30)
        #expect(m.stockCount == 35)
        #expect(!client.requests.values.contains { $0.kind == .refill })
    }

    @Test func refillStartsFromZeroWhenCountWentNegative() async throws {
        let m = try await service.add(stocked(0))
        try await service.log([key(m, 8)], as: .taken)
        #expect(m.stockCount == -1)
        try await service.refill(m, adding: 30)
        #expect(m.stockCount == 30)
    }

    @Test func invalidStockIsRejected() {
        #expect(stocked(-1).problems == [.invalidStock])
        #expect(stocked(.nan).problems == [.invalidStock])
    }

    @Test func lateLogKeepsGivenTime() async throws {
        let m = try await service.add(draft())
        let when = try date("2026-06-10T08:00:00+06:00")
        clock.now = try date("2026-06-11T09:00:00+06:00")
        try await service.log([key(m, 8)], as: .taken, at: when)
        #expect(try logs().first?.actedAt == when)
    }

    @Test func editingKeepsStockTakenMeanwhile() async throws {
        let m = try await service.add(stocked(10))
        let original = try MedicationDraft(m)
        try await service.handle(.taken, keys: [key(m, 8)])
        var edited = original
        edited.name = "Ace"
        edited.stock?.threshold = 3
        try await service.update(m, with: edited, original: original)
        #expect(m.stockCount == 9)
        #expect(m.refillThreshold == 3)
        edited.stock?.count = 50
        try await service.update(m, with: edited, original: original)
        #expect(m.stockCount == 50)
        edited.stock = nil
        try await service.update(m, with: edited, original: original)
        #expect(m.stockCount == nil)
    }

    @Test func lateLogFromBeforeCountingLeavesStock() async throws {
        let m = try await service.add(draft())
        clock.now = try date("2026-06-11T09:00:00+06:00")
        try await service.update(m, with: stocked(10))
        try await service.log([key(m, 8)], as: .taken, at: try date("2026-06-10T08:00:00+06:00"))
        #expect(m.stockCount == 10)
        try await service.undo(key(m, 8))
        #expect(m.stockCount == 10)
    }

    private func critical() -> MedicationDraft {
        var draft = draft()
        draft.isCritical = true
        return draft
    }

    @Test func onlyCriticalMedicineGetsAlarmAlongsideReminder() async throws {
        let normal = try await service.add(draft("Ace"))
        #expect(alarms.requests.isEmpty)
        let m = try await service.add(critical())
        #expect(alarms.sorted.first?.keys == [key(m, 8)])
        #expect(alarms.sorted.first?.title.contains("Napa") == false)
        #expect(Set(client.sorted.first?.keys ?? []) == [key(m, 8), key(normal, 8)])
    }

    @Test func ringingAlarmStopsOnlyWhenTaken() async throws {
        let m = try await service.add(critical())
        clock.now = try date("2026-06-10T08:01:00+06:00")
        await service.refresh()
        #expect(alarms.sorted.first?.keys == [key(m, 8)])
        try await service.log([key(m, 8)], as: .taken)
        #expect(!alarms.requests.values.contains { $0.keys == [key(m, 8)] })
        #expect(!alarms.requests.isEmpty)
    }

    @Test func refreshKeepsSameAlarms() async throws {
        try await service.add(critical())
        let before = Set(alarms.requests.keys)
        await service.refresh()
        #expect(Set(alarms.requests.keys) == before)
    }

    @Test func alarmFailureDoesNotStopReminders() async throws {
        alarms.error = CocoaError(.featureUnsupported)
        try await service.add(critical())
        #expect(service.reminderSyncFailed)
        #expect(!client.requests.isEmpty)
    }

    @Test func alarmWorksWithoutNotificationPermission() async throws {
        client.status = .denied
        try await service.add(critical())
        #expect(!alarms.requests.isEmpty)
    }
}
