import Domain
import Foundation
import Observation
import Persistence
import SwiftData

public enum ReminderDefaults {
    public static let showNames = "reminders.showNames"
    public static let followUps = "reminders.followUps"
}

/// Shob write ekhan diye jay, karon protiti write-er por reminder replan korte hoy.
@MainActor @Observable
public final class MedicationService {
    public struct InvalidDraft: Error {
        public let problems: Set<MedicationDraft.Problem>
    }

    public private(set) var authorization: ReminderAuthorization = .notDetermined
    public private(set) var alarmAuthorization: AlarmAuthorization = .notDetermined
    /// Reminder boshate na parle true. UI-te dekhate hobe, chup kora jabe na.
    public private(set) var reminderSyncFailed = false

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let client: any NotificationClient
    @ObservationIgnored private let alarms: any AlarmClient
    /// Widget-ke janate.
    @ObservationIgnored private let didRefresh: () -> Void
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: () -> Calendar
    @ObservationIgnored private var lastRefresh: Task<Void, Never>?

    public init(
        context: ModelContext, client: any NotificationClient, alarms: any AlarmClient,
        defaults: UserDefaults = .standard, didRefresh: @escaping () -> Void = {},
        now: @escaping () -> Date = { .now }, calendar: @escaping () -> Calendar = { .doses() }
    ) {
        defaults.register(defaults: [ReminderDefaults.showNames: false, ReminderDefaults.followUps: true])
        self.context = context
        self.client = client
        self.alarms = alarms
        self.didRefresh = didRefresh
        self.defaults = defaults
        self.now = now
        self.calendar = calendar
    }

    // MARK: Medication

    @discardableResult
    public func add(_ draft: MedicationDraft) async throws -> Medication {
        try validate(draft)
        let medication = Medication(
            name: trimmed(draft.name), strength: trimmed(draft.strength), form: draft.form,
            notes: draft.notes, createdAt: now())
        medication.isCritical = draft.isCritical
        medication.healthID = draft.healthID
        try await commit {
            context.insert(medication)
            apply(draft.stock, to: medication, at: now())
            if let schedule = draft.schedule { try start(schedule, for: medication, at: now()) }
        }
        return medication
    }

    /// `original` = form jokhon khola hoy. Form khola thakte notification theke dose log hole
    /// stock kome; user stock na bodlale sei notun count-i thakbe.
    public func update(
        _ medication: Medication, with draft: MedicationDraft, original: MedicationDraft? = nil
    ) async throws {
        try validate(draft)
        try await commit {
            medication.name = trimmed(draft.name)
            medication.strength = trimmed(draft.strength)
            medication.form = draft.form
            medication.notes = draft.notes
            medication.isCritical = draft.isCritical
            if let original, let stock = draft.stock, stock.count == original.stock?.count {
                medication.refillThreshold = stock.threshold
            } else {
                apply(draft.stock, to: medication, at: now())
            }
            let current = medication.currentSchedule
            // Shudhu naam bodlale notun version lage na.
            guard try current.map({ ScheduleDraft(try $0.domain()) }) != draft.schedule else { return }
            let date = now()
            current?.activeUntil = date
            if let schedule = draft.schedule { try start(schedule, for: medication, at: date) }
        }
    }

    public func archive(_ medication: Medication) async throws {
        // Ek-i muhurt duijaygay: `restore` ei duita mile kina dekhe schedule chine.
        let date = now()
        try await commit {
            medication.currentSchedule?.activeUntil = date
            medication.archivedAt = date
        }
    }

    public func restore(_ medication: Medication) async throws {
        try await commit {
            // Archive-er muhurte je version bondho hoyechilo shudhu setai abar chalu.
            if let last = medication.latestSchedule, last.activeUntil == medication.archivedAt {
                try start(ScheduleDraft(try last.domain()), for: medication, at: now())
            }
            medication.archivedAt = nil
        }
    }

    /// Notun kena oshudh jog. Hishab rinattok hoye thakle 0 theke shuru.
    public func refill(_ medication: Medication, adding amount: Double) async throws {
        guard amount.isFinite, amount > 0 else { return }
        try await commit { medication.stockCount = max(0, medication.stockCount ?? 0) + amount }
    }

    public func deleteEverything() async throws {
        try await commit {
            for medication in try context.fetch(FetchDescriptor<Medication>()) { context.delete(medication) }
        }
    }

    // MARK: Dose

    /// `date` dile purono din-er dose pore likha jay, noile ekhon.
    public func log(_ keys: [DoseKey], as status: LogStatus, at date: Date? = nil) async throws {
        try await commit {
            let medications = try context.fetch(FetchDescriptor<Medication>())
            for key in Set(keys) {
                guard let medication = medications.first(where: { $0.id == key.medicationID }) else { continue }
                let existing = medication.logs?.filter { $0.keyText == key.description } ?? []
                if let first = existing.first {
                    returnStock(of: first)
                    first.status = status
                    first.actedAt = date ?? now()
                    deductStock(for: first)
                    existing.dropFirst().forEach(remove)
                } else {
                    let log = DoseLog(
                        medication: medication, key: key, status: status, actedAt: date ?? now(),
                        amount: amount(of: key, for: medication))
                    context.insert(log)
                    deductStock(for: log)
                }
            }
        }
    }

    public func undo(_ key: DoseKey) async throws {
        let text: String? = key.description
        try await commit {
            try context.fetch(FetchDescriptor<DoseLog>(predicate: #Predicate { $0.keyText == text }))
                .forEach(remove)
        }
    }

    public func logAsNeeded(_ medication: Medication, amount: Double = 1) async throws {
        try await commit {
            let log = DoseLog(medication: medication, key: nil, status: .taken, actedAt: now(), amount: amount)
            context.insert(log)
            deductStock(for: log)
        }
    }

    public func delete(_ log: DoseLog) async throws {
        try await commit { remove(log) }
    }

    public func snooze(_ keys: [DoseKey]) async throws {
        guard !keys.isEmpty else { return }
        let plan = PlannedNotification(
            kind: .snooze, date: now().addingTimeInterval(ReminderPlanner.snoozeDelay), keys: keys)
        try await client.add(request(for: plan, names: try names(), lowStock: []))
        await refresh()
    }

    public func handle(_ action: ReminderAction, keys: [DoseKey]) async throws {
        switch action {
        case .taken: try await log(keys, as: .taken)
        case .skip: try await log(keys, as: .skipped)
        case .snooze: try await snooze(keys)
        }
    }

    // MARK: Reminder

    public func requestAuthorization() async {
        _ = try? await client.requestAuthorization()
        await refresh()
    }

    public func requestAlarmAuthorization() async {
        try? await alarms.requestAuthorization()
        await refresh()
    }

    /// Ek shomoy ekta-i cholbe, noile purono plan notun plan-er upor likhe dite pare.
    public func refresh() async {
        let previous = lastRefresh
        let task = Task {
            await previous?.value
            authorization = await client.authorization()
            alarmAuthorization = alarms.authorization()
            // Alarm notification-er upor nirbhor kore na: ektar permission na thakleo onno-ta cholbe.
            var failed = false
            do { try await syncAlarms() } catch { failed = true }
            do {
                // Permission na thakle UI `authorization` dekhe warning dey.
                if authorization == .allowed { try await sync() }
            } catch {
                failed = true
            }
            reminderSyncFailed = failed
            didRefresh()
        }
        lastRefresh = task
        await task.value
    }

    private func sync() async throws {
        let pending = await client.pending()
        let delivered = await client.delivered()

        // Ekhan theke `add` porjonto kono await nei, tai plan ar database mile.
        let medications = try context.fetch(FetchDescriptor<Medication>())
        let (schedules, foundCorrupt) = activeSchedules(of: medications)
        let lowStock = medications.filter(\.isLowOnStock).map(\.name).sorted()
        let logged = try recentlyLogged()
        let active = Set(medications.filter { $0.archivedAt == nil }.map(\.id))
        let snoozes = pending.filter { $0.kind == .snooze }.map { request in
            Snooze(date: request.date, keys: request.keys.filter { active.contains($0.medicationID) })
        }
        let names = try names()
        let wanted = ReminderPlanner.plan(
            schedules: schedules, logged: logged, snoozes: snoozes,
            followUps: defaults.bool(forKey: ReminderDefaults.followUps), refillNeeded: !lowStock.isEmpty,
            now: now(), calendar: calendar()
        ).map { request(for: $0, names: names, lowStock: lowStock) }

        let pendingSet = Set(pending)
        let wantedIDs = Set(wanted.map(\.id))
        // Age muchte hobe: 64 par hole iOS nijer moto request fele dey. Je id abar boshbe ta
        // mucha hoy na: iOS pore muche, tai notun-tao muche jete pare. `add` nijei replace kore.
        client.removePending(ids: pending.map(\.id).filter { !wantedIDs.contains($0) })
        client.removeDelivered(
            ids: delivered.filter { item in
                !item.keys.isEmpty
                    && item.keys.allSatisfy { logged.contains($0) || !active.contains($0.medicationID) }
            }.map(\.id))
        for request in wanted where !pendingSet.contains(request) { try await client.add(request) }
        if foundCorrupt { throw CorruptScheduleError() }
    }

    private func syncAlarms() async throws {
        guard alarmAuthorization == .allowed else { return }
        let medications = try context.fetch(FetchDescriptor<Medication>()).filter(\.isCritical)
        let plan = ReminderPlanner.alarms(
            schedules: activeSchedules(of: medications).schedules, logged: try recentlyLogged(), now: now(),
            calendar: calendar())
        let names = try names()
        func request(_ item: PlannedNotification) -> AlarmRequest {
            let text = ReminderText.make(
                for: item, names: names, lowStock: [], showNames: defaults.bool(forKey: ReminderDefaults.showNames))
            let showNames = defaults.bool(forKey: ReminderDefaults.showNames)
            return AlarmRequest(date: item.date, keys: item.keys, title: showNames ? text.body : text.title)
        }
        let wanted = plan.upcoming.map(request)
        let keep = Set((wanted + plan.ringing.map(request)).map(\.id))
        let scheduled = Set(try alarms.scheduled())
        for id in scheduled.subtracting(keep) { try alarms.cancel(id) }
        for request in wanted where !scheduled.contains(request.id) { try await alarms.schedule(request) }
    }

    private func activeSchedules(of medications: [Medication]) -> (schedules: [DoseSchedule], foundCorrupt: Bool) {
        var schedules: [DoseSchedule] = []
        var foundCorrupt = false
        for version in medications.filter({ $0.archivedAt == nil }).flatMap({ $0.schedules ?? [] }) {
            do { schedules.append(try version.domain()) } catch { foundCorrupt = true }
        }
        return (schedules, foundCorrupt)
    }

    /// Reminder shudhu gotokal theke shamner din dekhe, tai purono log lage na.
    private func recentlyLogged() throws -> Set<DoseKey> {
        let cutoff = now().addingTimeInterval(-7 * 86_400)
        return Set(
            try context.fetch(FetchDescriptor<DoseLog>(predicate: #Predicate { $0.actedAt > cutoff }))
                .compactMap(\.key))
    }

    private func request(
        for plan: PlannedNotification, names: [UUID: String], lowStock: [String]
    ) -> ReminderRequest {
        let text = ReminderText.make(
            for: plan, names: names, lowStock: lowStock,
            showNames: defaults.bool(forKey: ReminderDefaults.showNames))
        // iOS second porjonto rakhe, tulonar jonno ekhanei bhognangsho bad.
        let date = Date(timeIntervalSince1970: plan.date.timeIntervalSince1970.rounded(.down))
        return ReminderRequest(
            id: "\(plan.kind.rawValue)|\(Int(date.timeIntervalSince1970))", kind: plan.kind, date: date,
            keys: plan.keys, title: text.title, body: text.body)
    }

    // MARK: Helper

    /// Save fail korle memory-r bodol-o ferot, noile UI bhul jinish dekhabe.
    private func commit(_ changes: () throws -> Void) async throws {
        do {
            try changes()
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        await refresh()
    }

    private func start(_ draft: ScheduleDraft, for medication: Medication, at date: Date) throws {
        let schedule = DoseSchedule(
            medicationID: medication.id, rule: draft.rule, times: draft.times, amount: draft.amount,
            startDay: draft.startDay, endDay: draft.endDay, activeFrom: date)
        context.insert(try ScheduleVersion(schedule, medication: medication))
    }

    private func apply(_ stock: StockDraft?, to medication: Medication, at date: Date) {
        medication.stockCountedAt = stock == nil ? nil : date
        medication.stockCount = stock?.count
        medication.refillThreshold = stock?.threshold ?? 0
    }

    private func deductStock(for log: DoseLog) {
        guard log.status == .taken, let stock = log.medication?.stockCount,
            log.actedAt >= log.medication?.stockCountedAt ?? .distantPast
        else { return }
        log.medication?.stockCount = stock - log.amount
        log.stockDeducted = log.amount
    }

    private func returnStock(of log: DoseLog) {
        if let stock = log.medication?.stockCount { log.medication?.stockCount = stock + log.stockDeducted }
        log.stockDeducted = 0
    }

    private func remove(_ log: DoseLog) {
        returnStock(of: log)
        context.delete(log)
    }

    private func validate(_ draft: MedicationDraft) throws {
        guard draft.problems.isEmpty else { throw InvalidDraft(problems: draft.problems) }
    }

    private func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func names() throws -> [UUID: String] {
        Dictionary(
            try context.fetch(FetchDescriptor<Medication>()).map { ($0.id, $0.name) },
            uniquingKeysWith: { first, _ in first })
    }

    private func amount(of key: DoseKey, for medication: Medication) -> Double {
        (medication.schedules ?? [])
            .compactMap { try? $0.domain() }
            .flatMap { $0.occurrences(on: key.day, calendar: calendar()) }
            .last { $0.key == key }?.amount ?? 1
    }
}
