import Persistence
import Reminders
import SwiftUI

/// Notun kena oshudh-er shonkha jog kore.
struct RefillSheet: View {
    @Environment(MedicationService.self) private var service
    @Environment(\.dismiss) private var dismiss
    let medication: Medication
    @State private var text = ""
    @State private var saving = false
    @State private var failed = false
    @FocusState private var focused: Bool

    private var amount: Double? {
        parseNumber(text).flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(loc("Number added"), text: $text)
                        .keyboardType(.decimalPad)
                        .focused($focused)
                        .frame(minHeight: 44)
                } header: {
                    Text(medication.name)
                } footer: {
                    Text(medication.stockLeftText ?? "")
                }
            }
            .navigationTitle(loc("Refill"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(loc("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(loc("Add"), action: save)
                        .disabled(amount == nil || saving)
                }
            }
            .saveErrorAlert($failed)
        }
        .onAppear { focused = true }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard let amount else { return }
        saving = true
        Task {
            do {
                try await service.refill(medication, adding: amount)
                dismiss()
            } catch {
                failed = true
                saving = false
            }
        }
    }
}
