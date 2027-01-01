import CoreTransferable
import DesignSystem
import Domain
import Persistence
import Reminders
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Medication.name) private var medications: [Medication]
    /// Mash-er 1 tarikh. nil mane cholti mash.
    @State private var shownMonth: LocalDay?
    @State private var filter: UUID?
    /// Dekhano mash-er status. Body-te bar bar hishab na kore ekhane rakha.
    @State private var statuses: [LocalDay: [DoseStatus]] = [:]
    @State private var today = LocalDay(.now, calendar: .doses())
    @State private var selected: LocalDay?

    private var month: LocalDay { shownMonth ?? today.startOfMonth }

    private var hasHistory: Bool {
        medications.contains { !($0.logs ?? []).isEmpty || !($0.schedules ?? []).isEmpty }
    }

    var body: some View {
        NavigationStack {
            Group {
                if hasHistory {
                    List {
                        filterSection
                        calendarSection
                        adherenceSection
                    }
                } else {
                    ContentUnavailableView(loc("No history yet"), systemImage: "calendar")
                }
            }
            .navigationTitle(loc("History"))
            .toolbar {
                if hasHistory { exportLink }
            }
            .navigationDestination(item: $selected) { DayDetailView(day: $0, filter: filter) }
        }
        .onAppear(perform: reload)
        .onChange(of: shownMonth) { reload() }
        .onChange(of: filter) { reload() }
        .onChange(of: medications) { reload() }
        .onChange(of: scenePhase) { reload() }
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in reload() }
    }

    private func reload() {
        let calendar = Calendar.doses()
        today = LocalDay(.now, calendar: calendar)
        // Delete hoye jawa oshudh filter-e atke thakbe na.
        if !medications.contains(where: { $0.id == filter }) { filter = nil }
        let items = DoseItem.items(
            from: month, through: min(month.nextMonth.adding(days: -1), today),
            medications: medications.filter { filter == nil || $0.id == filter }, now: .now, calendar: calendar)
        statuses = items.mapValues { $0.map(\.status) }
    }

    private var exportLink: some View {
        let context = context
        let name = "Pillora-\(LocalDay(.now, calendar: .doses())).csv"
        let file = HistoryFile(name: name) {
            HistoryExport.csv(
                medications: try context.fetch(FetchDescriptor<Medication>()), now: .now, calendar: .doses())
        }
        return ShareLink(item: file, preview: SharePreview(name)) {
            Label(loc("Export history"), systemImage: "square.and.arrow.up")
        }
    }

    private var filterSection: some View {
        Section {
            Picker(loc("Medicine"), selection: $filter) {
                Text(loc("All medicines")).tag(UUID?.none)
                ForEach(medications) { medication in
                    let name = [medication.name, medication.strength].filter { !$0.isEmpty }
                        .joined(separator: " ")
                    Text(medication.archivedAt == nil ? name : loc("\(name) (archived)"))
                        .tag(UUID?.some(medication.id))
                }
            }
            .frame(minHeight: 44)
        }
    }

    // MARK: Calendar

    private var calendarSection: some View {
        Section {
            monthHeader
            if typeSize.isAccessibilitySize {
                // Boro text-e 7 column dhore na, tai din-gulo list-e.
                ForEach(daysInMonth.filter { $0 <= today }.reversed(), id: \.self) { dayRow($0) }
            } else {
                grid
                legend
            }
        }
    }

    private var daysInMonth: [LocalDay] {
        (0..<month.days(until: month.nextMonth)).map { month.adding(days: $0) }
    }

    private var monthHeader: some View {
        HStack {
            monthButton(loc("Previous month"), "chevron.backward") {
                shownMonth = month.adding(days: -1).startOfMonth
            }
            Text(month.formatted(.dateTime.month(.wide).year()))
                .font(.headline)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            monthButton(loc("Next month"), "chevron.forward") { shownMonth = month.nextMonth }
                .disabled(month >= today.startOfMonth)
        }
    }

    private func monthButton(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .labelStyle(.iconOnly)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
    }

    private var grid: some View {
        let blanks = orderedWeekdays.firstIndex(of: month.weekday) ?? 0
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 4) {
            ForEach(orderedWeekdays, id: \.self) { day in
                Text(weekdayName(day, short: true))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityHidden(true)
            }
            // Weekday-r Int id-r sathe mile gele SwiftUI cell bad dey: blank rinattok, din-er id LocalDay.
            ForEach(0..<blanks, id: \.self) { Color.clear.frame(height: 1).id(-1 - $0) }
            ForEach(daysInMonth, id: \.self) { dayCell($0) }
        }
        .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
    }

    private func dayCell(_ day: LocalDay) -> some View {
        let mark = mark(day)
        let isToday = day == today
        let label = [
            day.formatted(.dateTime.weekday(.wide).day().month(.wide)),
            isToday ? loc("Today") : nil, mark?.text,
        ].compactMap { $0 }.joined(separator: ", ")
        return Button {
            selected = day
        } label: {
            VStack(spacing: 2) {
                Text(day.day.formatted())
                    .fontWeight(isToday ? .bold : .regular)
                    .foregroundStyle(day > today ? .tertiary : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Image(systemName: mark?.icon ?? "circle")
                    .foregroundStyle(mark?.color ?? .clear)
                    .opacity(mark == nil ? 0 : 1)
                    .font(.footnote)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .overlay {
                if isToday { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.brand, lineWidth: 2) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(day > today)
        .accessibilityLabel(label)
    }

    private func dayRow(_ day: LocalDay) -> some View {
        Button {
            selected = day
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .fontWeight(day == today ? .bold : .regular)
                if day == today { Text(loc("Today")).foregroundStyle(Color.brand) }
                if let mark = mark(day) {
                    Label {
                        Text(mark.text).foregroundStyle(.secondary)
                    } icon: {
                        Image(systemName: mark.icon).foregroundStyle(mark.color)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private enum DayMark: CaseIterable {
        case all, partial, nothing

        var text: String {
            switch self {
            case .all: loc("All taken")
            case .partial: loc("Some skipped or missed")
            case .nothing: loc("None taken")
            }
        }

        var icon: String {
            switch self {
            case .all: "checkmark.circle.fill"
            case .partial: "circle.lefthalf.filled"
            case .nothing: "xmark.circle.fill"
            }
        }

        var color: Color {
            switch self {
            case .all: .brand
            case .partial: .orange
            case .nothing: .red
            }
        }
    }

    private func mark(_ day: LocalDay) -> DayMark? {
        guard day <= today, let statuses = statuses[day] else { return nil }
        // Aajker dose baki thakte "shob kheyeche" bola jay na.
        if day == today && statuses.contains(where: { $0 == .upcoming || $0 == .due }) { return nil }
        let adherence = Adherence(statuses)
        if adherence.total == 0 { return nil }
        if adherence.taken == adherence.total { return .all }
        return adherence.taken == 0 ? .nothing : .partial
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(DayMark.allCases, id: \.self) { mark in
                Label {
                    Text(mark.text)
                } icon: {
                    Image(systemName: mark.icon).foregroundStyle(mark.color)
                }
            }
        }
        .font(.footnote)
        .accessibilityElement(children: .combine)
    }

    // MARK: Adherence

    private var adherenceSection: some View {
        let adherence = Adherence(statuses.values.joined())
        return Section(loc("Adherence for the month")) {
            if let rate = adherence.rate {
                // Niche round kora, jate ekta miss thakleo 100% na dekhay.
                Text(rate.formatted(.percent.precision(.fractionLength(0)).rounded(rule: .down)))
                    .font(.largeTitle.bold())
                count(loc("Taken count"), adherence.taken, "checkmark.circle.fill")
                count(loc("Skipped"), adherence.skipped, "forward.circle.fill")
                count(loc("Missed"), adherence.missed, "exclamationmark.circle.fill")
            } else {
                Text(loc("No doses yet"))
            }
        }
    }

    private func count(_ title: String, _ value: Int, _ icon: String) -> some View {
        LabeledContent {
            Text(value.formatted())
        } label: {
            Label(title, systemImage: icon)
        }
    }
}

extension LocalDay {
    var startOfMonth: LocalDay { adding(days: 1 - day) }
    var nextMonth: LocalDay { startOfMonth.adding(days: 31).startOfMonth }

    /// Device-er calendar jai hok, Gregorian tarikh; bhasha locale-er.
    func formatted(_ style: Date.FormatStyle) -> String {
        var style = style
        style.calendar = .doses()
        return noon(in: .doses()).formatted(style)
    }
}

/// Share korar shomoy-i CSV banano hoy, body-te na.
private struct HistoryFile: Transferable {
    let name: String
    let data: @MainActor @Sendable () throws -> Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { file in try await file.data() }
            .suggestedFileName { $0.name }
    }
}

// MARK: Din

private struct DayDetailView: View {
    @Environment(MedicationService.self) private var service
    @Query(sort: \Medication.name) private var medications: [Medication]
    let day: LocalDay
    let filter: UUID?
    @State private var failed = false

    var body: some View {
        let shown = medications.filter { filter == nil || $0.id == filter }
        let calendar = Calendar.doses()
        let items = DoseItem.items(on: day, medications: shown, now: .now, calendar: calendar)
        let logs: [DoseLog] = shown.flatMap { $0.logs ?? [] }
        let onDay = logs.filter { $0.keyText == nil && LocalDay($0.actedAt, calendar: calendar) == day }
        let extra = onDay.sorted { $0.actedAt < $1.actedAt }

        return List {
            if items.isEmpty && extra.isEmpty {
                ContentUnavailableView(loc("No doses on this day"), systemImage: "calendar")
            }
            if !items.isEmpty {
                Section { ForEach(items) { row($0) } }
            }
            if !extra.isEmpty {
                Section(loc("As needed")) { ForEach(extra) { extraRow($0) } }
            }
        }
        .navigationTitle(day.formatted(.dateTime.day().month(.wide).year()))
        .navigationBarTitleDisplayMode(.inline)
        .saveErrorAlert($failed)
    }

    private func row(_ item: DoseItem) -> some View {
        // Oshudh-er naam pore bodlate pare, tai log thakle tar naam.
        let log = item.log
        let name = log?.medicationName ?? item.medication.name
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.date.timeText).foregroundStyle(.secondary)
                details(name: name, strength: log?.strength ?? item.medication.strength, amount: item.amount)
                StatusLabel(item: item)
            }
            .accessibilityElement(children: .combine)

            switch item.status {
            case .missed:
                Button(loc("Record as taken")) { record(item, .taken) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel(loc("Mark \(name) as taken"))
                Button(loc("Record as skipped")) { record(item, .skipped) }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(loc("Skip \(name)"))
            case .logged:
                undoButton(name) { try await service.undo(item.key) }
            case .upcoming, .due:
                EmptyView()
            }
        }
        .controlSize(.large)
        .padding(.vertical, 4)
    }

    private func extraRow(_ log: DoseLog) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                details(name: log.medicationName, strength: log.strength, amount: log.amount)
                Label(loc("Taken at \(log.actedAt.timeText)"), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color.brand)
            }
            .accessibilityElement(children: .combine)
            undoButton(log.medicationName) { try await service.delete(log) }
        }
        .controlSize(.large)
        .padding(.vertical, 4)
    }

    @ViewBuilder private func details(name: String, strength: String, amount: Double) -> some View {
        Text(name).font(.headline)
        if !strength.isEmpty { Text(strength) }
        Text(loc("Amount: \(amount.formatted())")).foregroundStyle(.secondary)
    }

    private func undoButton(_ name: String, action: @escaping () async throws -> Void) -> some View {
        Button(loc("Undo")) { run(action) }
            .buttonStyle(.bordered)
            .accessibilityLabel(loc("Undo \(name)"))
    }

    private func record(_ item: DoseItem, _ status: LogStatus) {
        run { try await service.log([item.key], as: status, at: item.date) }
    }

    private func run(_ action: @escaping () async throws -> Void) {
        Task {
            do { try await action() } catch { failed = true }
        }
    }
}
