import Domain
import Foundation

/// Schedule pora na gele chup kore bad dewa jabe na: user-er reminder haray.
public struct CorruptScheduleError: Error {
    public init() {}
}

extension Medication {
    public var form: MedicationForm {
        get { MedicationForm(rawValue: formRaw) ?? .other }
        set { formRaw = newValue.rawValue }
    }

    public var isLowOnStock: Bool {
        archivedAt == nil && stockCount.map { $0 <= refillThreshold } ?? false
    }

    /// Shobcheye notun version. As-needed oshudh-e nil.
    public var latestSchedule: ScheduleVersion? {
        schedules?.max { $0.activeFrom < $1.activeFrom }
    }

    /// Ekhon cholche emon schedule. Archive ba as-needed hole nil.
    public var currentSchedule: ScheduleVersion? {
        latestSchedule.flatMap { $0.activeUntil == nil ? $0 : nil }
    }
}

extension ScheduleVersion {
    public convenience init(_ schedule: DoseSchedule, medication: Medication) throws {
        self.init()
        ruleData = try JSONEncoder().encode(schedule.rule)
        minutesOfDay = schedule.times.map(\.minuteOfDay)
        amount = schedule.amount
        startDayText = schedule.startDay.description
        endDayText = schedule.endDay?.description
        activeFrom = schedule.activeFrom
        activeUntil = schedule.activeUntil
        self.medication = medication
    }

    public func domain() throws -> DoseSchedule {
        let times = minutesOfDay.compactMap { TimeOfDay(minuteOfDay: $0) }
        let endDay = endDayText.flatMap { LocalDay($0) }
        guard let medicationID = medication?.id,
            let rule = try? JSONDecoder().decode(ScheduleRule.self, from: ruleData), rule.isValid,
            !times.isEmpty, times.count == minutesOfDay.count,
            let startDay = LocalDay(startDayText), (endDay == nil) == (endDayText == nil)
        else { throw CorruptScheduleError() }
        return DoseSchedule(
            medicationID: medicationID, rule: rule, times: times, amount: amount, startDay: startDay,
            endDay: endDay, activeFrom: activeFrom, activeUntil: activeUntil)
    }
}

extension DoseLog {
    public convenience init(
        medication: Medication, key: DoseKey?, status: LogStatus, actedAt: Date, amount: Double
    ) {
        self.init()
        self.medication = medication
        keyText = key?.description
        statusRaw = status.rawValue
        self.actedAt = actedAt
        self.amount = amount
        medicationName = medication.name
        strength = medication.strength
    }

    public var key: DoseKey? { keyText.flatMap { DoseKey($0) } }

    public var status: LogStatus {
        get { LogStatus(rawValue: statusRaw) ?? .skipped }
        set { statusRaw = newValue.rawValue }
    }
}
