import HealthKit
import Persistence
import Reminders
import SwiftData
import SwiftUI

/// Apple Health-er oshudh-er talika. Bachle form khole. Health dose-er shomoy dey na, tai user-i boshay.
struct HealthImport: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var medications: [Medication]
    @State private var found: [HKUserAnnotatedMedication]?
    @State private var editor: EditorTarget?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                if let found, !found.isEmpty {
                    Section {
                        ForEach(found, id: \.medication.identifier) { row($0) }
                    } footer: {
                        Text(loc("Health does not share dose times, so you set them here. If Health also reminds you, turn that off to avoid two reminders."))
                    }
                }
            }
            .overlay {
                if failed {
                    ContentUnavailableView(
                        loc("Could not read from Health"), systemImage: "exclamationmark.triangle",
                        description: Text(loc("Close this and try again.")))
                } else if let found {
                    if found.isEmpty {
                        // Permission na dile-o Health faka talika dey, alada kore bojhar upay nei.
                        ContentUnavailableView(
                            loc("No medicines to import"), systemImage: "pills",
                            description: Text(loc("Add medicines in the Health app, then choose which ones to share with Pillora.")))
                    }
                } else {
                    ProgressView()
                }
            }
            .navigationTitle(loc("Import from Health"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(loc("Close")) { dismiss() } }
            }
        }
        .task { await load() }
        .sheet(item: $editor) { MedicationEditor(target: $0) }
    }

    @ViewBuilder private func row(_ item: HKUserAnnotatedMedication) -> some View {
        let draft = MedicationDraft(item)
        if medications.contains(where: { $0.matches(item.medication.identifier) }) {
            HStack {
                Text(draft.name).frame(maxWidth: .infinity, alignment: .leading)
                Label(loc("Added"), systemImage: "checkmark").foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        } else {
            Button {
                editor = EditorTarget(draft: draft)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(draft.name).font(.headline)
                    if medications.contains(where: { $0.name.localizedCaseInsensitiveCompare(draft.name) == .orderedSame }) {
                        Label(loc("You already have a medicine with this name"), systemImage: "exclamationmark.triangle")
                            .font(.subheadline)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    private func load() async {
        // Editor bondho hole `.task` abar chalu hote pare, tokhon permission abar chawa jabe na.
        guard found == nil else { return }
        let store = HKHealthStore()
        do {
            try await store.requestPerObjectReadAuthorization(for: .userAnnotatedMedicationType(), predicate: nil)
            found = try await HKUserAnnotatedMedicationQueryDescriptor().result(for: store)
                .filter { !$0.isArchived }
        } catch {
            failed = true
        }
    }
}

extension MedicationDraft {
    init(_ item: HKUserAnnotatedMedication) {
        let official = item.medication.displayText
        let nickname = item.nickname ?? ""
        // Shomoy faka: andaje kichu boshale bhul shomoy-e reminder ashto. Faka thakle Save bondho.
        var schedule = ScheduleDraft.standard
        schedule.times = []
        self.init(
            name: nickname.isEmpty ? official : nickname, form: MedicationForm(item.medication.generalForm),
            // Nickname-e dose-er matra thake na, tai asol naam note-e.
            notes: nickname.isEmpty ? "" : official, schedule: item.hasSchedule ? schedule : nil)
        healthID = try? NSKeyedArchiver.archivedData(
            withRootObject: item.medication.identifier, requiringSecureCoding: true)
    }
}

extension MedicationForm {
    init(_ form: HKMedicationGeneralForm) {
        self =
            switch form {
            case .tablet: .tablet
            case .capsule: .capsule
            case .liquid: .liquid
            case .injection: .injection
            case .drops: .drops
            case .inhaler: .inhaler
            case .cream, .ointment, .gel, .lotion: .cream
            default: .other
            }
    }
}

extension Medication {
    /// Byte na, object milano hoy: archive-er byte iOS version-e bodlate pare.
    fileprivate func matches(_ identifier: HKHealthConceptIdentifier) -> Bool {
        guard let healthID else { return false }
        return (try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKHealthConceptIdentifier.self, from: healthID))
            == identifier
    }
}
