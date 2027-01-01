import DesignSystem
import Domain
import Persistence
import Reminders
import SwiftData
import SwiftUI

struct TodayView: View {
    @Environment(MedicationService.self) private var service
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query(sort: \Medication.name) private var medications: [Medication]
    @State private var editor: EditorTarget?
    @State private var refilling: Medication?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            // Proti minute-e abar hishab, jate status ar din nije theke bodlay.
            TimelineView(.everyMinute) { context in
                list(now: context.date)
            }
            .navigationTitle(loc("Today"))
        }
        .sheet(item: $editor) { MedicationEditor(target: $0) }
        .sheet(item: $refilling) { RefillSheet(medication: $0) }
        .saveErrorAlert($failed)
    }

    private func list(now: Date) -> some View {
        let calendar = Calendar.doses()
        let today = LocalDay(now, calendar: calendar)
        let items = DoseItem.items(on: today, medications: medications, now: now, calendar: calendar)
        let extraLogs = asNeededLogs(on: today, calendar: calendar)
        let hasMedicines = medications.contains { $0.archivedAt == nil }

        return List {
            warnings
            lowStockSection
            if !hasMedicines && items.isEmpty && extraLogs.isEmpty {
                noMedicines
            } else if items.isEmpty {
                ContentUnavailableView(loc("No doses today"), systemImage: "checkmark.circle")
            }
            doseSections(items)
            asNeededSections(extraLogs)
        }
    }

    private func asNeededLogs(on day: LocalDay, calendar: Calendar) -> [DoseLog] {
        let all: [DoseLog] = medications.flatMap { $0.logs ?? [] }
        let today = all.filter { $0.keyText == nil && LocalDay($0.actedAt, calendar: calendar) == day }
        return today.sorted { $0.actedAt < $1.actedAt }
    }

    private func doseSections(_ items: [DoseItem]) -> some View {
        let groups: [Date: [DoseItem]] = Dictionary(grouping: items, by: \.date)
        return ForEach(groups.keys.sorted(), id: \.self) { (date: Date) in
            Section(date.timeText) {
                ForEach(groups[date] ?? []) { row($0) }
            }
        }
    }

    @ViewBuilder private func asNeededSections(_ logs: [DoseLog]) -> some View {
        let asNeeded = medications.filter { $0.archivedAt == nil && $0.currentSchedule == nil }
        if !asNeeded.isEmpty {
            Section(loc("As needed")) {
                ForEach(asNeeded) { asNeededRow($0) }
            }
        }
        if !logs.isEmpty {
            Section(loc("Taken as needed today")) {
                ForEach(logs) { extraRow($0) }
            }
        }
    }

    private var noMedicines: some View {
        ContentUnavailableView {
            Label(loc("No medications yet"), systemImage: "pills")
        } description: {
            Text(loc("Add a medicine to get reminders."))
        } actions: {
            Button(loc("Add medicine")) { editor = .new }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
    }

    private func extraRow(_ log: DoseLog) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(log.medicationName).font(.headline)
            if !log.strength.isEmpty { Text(log.strength) }
            Label(loc("Taken at \(log.actedAt.timeText)"), systemImage: "checkmark.circle.fill")
                .foregroundStyle(Color.brand)
        }
        .accessibilityElement(children: .combine)
        .swipeActions {
            Button(loc("Delete"), role: .destructive) {
                run { try await service.delete(log) }
            }
        }
    }

    @ViewBuilder private var warnings: some View {
        if service.authorization == .denied {
            Section {
                warning(loc("Notifications are off. You will not get any reminders."))
                Button(loc("Open notification settings")) {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
                .frame(minHeight: 44)
            }
        } else if service.authorization == .notDetermined {
            Section {
                warning(loc("Reminders are not allowed yet."))
                Button(loc("Allow reminders")) {
                    Task { await service.requestAuthorization() }
                }
                .frame(minHeight: 44)
            }
        }
        if service.alarmAuthorization == .denied,
            medications.contains(where: { $0.isCritical && $0.archivedAt == nil && $0.currentSchedule != nil })
        {
            Section { AlarmDeniedWarning() }
        }
        if service.reminderSyncFailed {
            Section {
                warning(loc("Some reminders could not be set. Check your medicines and open Pillora again."))
            }
        }
    }

    @ViewBuilder private var lowStockSection: some View {
        let low = medications.filter(\.isLowOnStock)
        if !low.isEmpty {
            Section(loc("Running low")) {
                ForEach(low) { medication in
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(medication.name).font(.headline)
                            warning(medication.stockLeftText ?? "")
                        }
                        .accessibilityElement(children: .combine)
                        Button(loc("Refill")) { refilling = medication }
                            .buttonStyle(.bordered)
                            .controlSize(.large)
                            .accessibilityLabel(loc("Refill \(medication.name)"))
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func warning(_ text: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }

    private func row(_ item: DoseItem) -> some View {
        let name = item.medication.name
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.headline)
                if !item.medication.strength.isEmpty { Text(item.medication.strength) }
                Text(loc("Amount: \(item.amount.formatted())"))
                    .foregroundStyle(.secondary)
                StatusLabel(item: item)
            }
            .accessibilityElement(children: .combine)

            layout {
                if case .logged = item.status {
                    // Log kora dose shudhu Undo diye bodlano jay.
                    Button(loc("Undo")) { run { try await service.undo(item.key) } }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(loc("Undo \(name)"))
                } else {
                    Button(loc("Taken")) { run { try await service.log([item.key], as: .taken) } }
                        .buttonStyle(.borderedProminent)
                        .accessibilityLabel(loc("Mark \(name) as taken"))
                    Button(loc("Skip")) { run { try await service.log([item.key], as: .skipped) } }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(loc("Skip \(name)"))
                }
            }
            .controlSize(.large)
        }
        .padding(.vertical, 4)
    }

    private func asNeededRow(_ medication: Medication) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(medication.name).font(.headline)
                if !medication.strength.isEmpty { Text(medication.strength) }
            }
            .accessibilityElement(children: .combine)
            Button(loc("Log dose")) { run { try await service.logAsNeeded(medication) } }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityLabel(loc("Log \(medication.name)"))
        }
        .padding(.vertical, 4)
    }

    private func run(_ action: @escaping () async throws -> Void) {
        Task {
            do { try await action() } catch { failed = true }
        }
    }
}
