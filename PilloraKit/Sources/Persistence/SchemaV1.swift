import Foundation
import SwiftData

// CloudKit-er niyom: `.unique` na, shob property-te default ba optional, relationship optional.
// Release-er por ei schema bodlano jabe na, SchemaV2 banate hobe.
public enum SchemaV1: VersionedSchema {
    public static let versionIdentifier = Schema.Version(1, 0, 0)
    public static var models: [any PersistentModel.Type] {
        [Medication.self, ScheduleVersion.self, DoseLog.self]
    }

    @Model
    public final class Medication {
        public internal(set) var id: UUID = UUID()
        public var name: String = ""
        /// Jemon "500 mg"
        public var strength: String = ""
        public var formRaw: String = MedicationForm.tablet.rawValue
        public var notes: String = ""
        public var createdAt: Date = Date.distantPast
        public var archivedAt: Date?
        @Relationship(deleteRule: .cascade, inverse: \ScheduleVersion.medication)
        public var schedules: [ScheduleVersion]? = []
        @Relationship(deleteRule: .cascade, inverse: \DoseLog.medication)
        public var logs: [DoseLog]? = []

        public init(name: String, strength: String, form: MedicationForm, notes: String, createdAt: Date) {
            self.name = name
            self.strength = strength
            self.formRaw = form.rawValue
            self.notes = notes
            self.createdAt = createdAt
        }
    }

    @Model
    public final class ScheduleVersion {
        public var medication: Medication?
        var ruleData: Data = Data()
        var minutesOfDay: [Int] = []
        public var amount: Double = 1
        var startDayText: String = ""
        var endDayText: String?
        public var activeFrom: Date = Date.distantPast
        public var activeUntil: Date?

        init() {}
    }

    @Model
    public final class DoseLog {
        public var medication: Medication?
        /// As-needed dose-e nil.
        public internal(set) var keyText: String?
        public internal(set) var statusRaw: String = ""
        public var actedAt: Date = Date.distantPast
        public var amount: Double = 1
        /// Pore naam bodlaleo history-te purono naam thake.
        public var medicationName: String = ""
        public var strength: String = ""

        init() {}
    }
}

public typealias Medication = SchemaV1.Medication
public typealias ScheduleVersion = SchemaV1.ScheduleVersion
public typealias DoseLog = SchemaV1.DoseLog

public enum MedicationForm: String, CaseIterable, Sendable {
    case tablet, capsule, liquid, injection, drops, inhaler, cream, other
}
