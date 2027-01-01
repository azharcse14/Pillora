import Persistence
import Reminders
import SwiftData
import SwiftUI

struct MedicationsView: View {
    @Environment(MedicationService.self) private var service
    @Query(sort: \Medication.name) private var medications: [Medication]
    @State private var editor: EditorTarget?
    @State private var archiving: Medication?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                let active = medications.filter { $0.archivedAt == nil }
                let archived = medications.filter { $0.archivedAt != nil }

                if active.isEmpty {
                    ContentUnavailableView {
                        Label(loc("No medications yet"), systemImage: "pills")
                    } actions: {
                        Button(loc("Add medicine")) { editor = .new }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                    }
                }

                ForEach(active) { medication in
                    Button {
                        edit(medication)
                    } label: {
                        row(medication, detail: medication.scheduleSummary)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .swipeActions(allowsFullSwipe: false) {
                        Button(loc("Archive"), systemImage: "archivebox") { archiving = medication }
                            .tint(.orange)
                    }
                }

                if !archived.isEmpty {
                    Section(loc("Archived")) {
                        ForEach(archived) { medication in
                            VStack(alignment: .leading, spacing: 8) {
                                row(medication, detail: nil)
                                Button(loc("Restore")) {
                                    run { try await service.restore(medication) }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.large)
                                .accessibilityLabel(loc("Restore \(medication.name)"))
                            }
                        }
                    }
                }
            }
            .navigationTitle(loc("Medications"))
            .toolbar {
                Button(loc("Add medicine"), systemImage: "plus") { editor = .new }
            }
        }
        .sheet(item: $editor) { MedicationEditor(target: $0) }
        .alert(
            loc("Archive this medicine?"),
            isPresented: Binding(get: { archiving != nil }, set: { if !$0 { archiving = nil } }),
            presenting: archiving
        ) { medication in
            Button(loc("Archive"), role: .destructive) {
                run { try await service.archive(medication) }
            }
            Button(loc("Cancel"), role: .cancel) {}
        } message: { medication in
            Text(loc("Reminders for \(medication.name) will stop. Its history is kept and you can restore it later."))
        }
        .saveErrorAlert($failed)
    }

    private func row(_ medication: Medication, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(medication.name).font(.headline)
            if !medication.strength.isEmpty { Text(medication.strength) }
            if let detail { Text(detail).foregroundStyle(.secondary) }
        }
        .accessibilityElement(children: .combine)
    }

    private func edit(_ medication: Medication) {
        do {
            editor = EditorTarget(medication: medication, draft: try MedicationDraft(medication))
        } catch {
            failed = true
        }
    }

    private func run(_ action: @escaping () async throws -> Void) {
        Task {
            do { try await action() } catch { failed = true }
        }
    }
}
