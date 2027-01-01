import Domain
import Foundation
import Persistence

public struct ScheduleDraft: Hashable, Sendable {
    public var rule: ScheduleRule
    public var times: [TimeOfDay]
    public var amount: Double
    public var startDay: LocalDay
    public var endDay: LocalDay?

    public init(
        rule: ScheduleRule = .daily, times: [TimeOfDay], amount: Double = 1, startDay: LocalDay,
        endDay: LocalDay? = nil
    ) {
        self.rule = rule
        self.times = times
        self.amount = amount
        self.startDay = startDay
        self.endDay = endDay
    }

    init(_ schedule: DoseSchedule) {
        self.init(
            rule: schedule.rule, times: schedule.times, amount: schedule.amount,
            startDay: schedule.startDay, endDay: schedule.endDay)
    }
}

public struct StockDraft: Hashable, Sendable {
    public var count: Double
    public var threshold: Double

    public init(count: Double, threshold: Double) {
        self.count = count
        self.threshold = threshold
    }
}

/// Add/edit form-er data.
public struct MedicationDraft: Hashable, Sendable {
    public enum Problem: Hashable, Sendable {
        case emptyName, noTimes, invalidRule, invalidAmount, endsBeforeStart, invalidStock
    }

    public var name: String
    public var strength: String
    public var form: MedicationForm
    public var notes: String
    /// Notification-er shathe alarm-o
    public var isCritical = false
    /// Shudhu Apple Health theke ana notun oshudh-e
    public var healthID: Data?
    /// nil mane as-needed
    public var schedule: ScheduleDraft?
    /// nil mane stock gona hobe na
    public var stock: StockDraft?

    public init(
        name: String = "", strength: String = "", form: MedicationForm = .tablet, notes: String = "",
        schedule: ScheduleDraft?, stock: StockDraft? = nil
    ) {
        self.name = name
        self.strength = strength
        self.form = form
        self.notes = notes
        self.schedule = schedule
        self.stock = stock
    }

    public init(_ medication: Medication) throws {
        self.init(
            name: medication.name, strength: medication.strength, form: medication.form,
            notes: medication.notes,
            schedule: try medication.currentSchedule.map { ScheduleDraft(try $0.domain()) },
            stock: medication.stockCount.map {
                StockDraft(count: max(0, $0), threshold: medication.refillThreshold)
            })
        isCritical = medication.isCritical
    }

    public var problems: Set<Problem> {
        var found: Set<Problem> = []
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { found.insert(.emptyName) }
        if let schedule {
            if schedule.times.isEmpty { found.insert(.noTimes) }
            if !schedule.rule.isValid { found.insert(.invalidRule) }
            if !(schedule.amount.isFinite && schedule.amount > 0) { found.insert(.invalidAmount) }
            if let end = schedule.endDay, end < schedule.startDay { found.insert(.endsBeforeStart) }
        }
        if let stock,
            ![stock.count, stock.threshold].allSatisfy({ $0.isFinite && $0 >= 0 })
        { found.insert(.invalidStock) }
        return found
    }
}
