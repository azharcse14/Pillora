import Domain
import Persistence
import Reminders
import SwiftUI

/// Add/edit form. `MedicationForm` naam-ta oshudh-er dhoron-er jonno newa, tai "Editor".
struct MedicationEditor: View {
    @Environment(MedicationService.self) private var service
    @Environment(\.dismiss) private var dismiss

    private let medication: Medication?
    private let original: MedicationDraft
    @State private var draft: MedicationDraft
    /// As-needed toggle off korle ager schedule ferot pabar jonno alada rakha.
    @State private var asNeeded: Bool
    /// Toggle off korleo lekha thake, tai draft.stock theke alada.
    @State private var tracksStock: Bool
    @State private var countText: String
    @State private var thresholdText: String
    @State private var timeEdit: TimeEdit?
    @State private var confirmDiscard = false
    @State private var saving = false
    @State private var failed = false

    init(target: EditorTarget) {
        medication = target.medication
        original = target.draft
        var draft = target.draft
        draft.schedule = draft.schedule ?? .standard
        _draft = State(initialValue: draft)
        _asNeeded = State(initialValue: target.draft.schedule == nil)
        _tracksStock = State(initialValue: target.draft.stock != nil)
        _countText = State(initialValue: fieldText(target.draft.stock?.count ?? 30))
        _thresholdText = State(initialValue: fieldText(target.draft.stock?.threshold ?? 5))
    }

    private var result: MedicationDraft {
        var result = draft
        if asNeeded { result.schedule = nil }
        // Porte na parle NaN, tate `.invalidStock` hoy ar Save bondho thake.
        result.stock =
            tracksStock
            ? StockDraft(count: parseNumber(countText) ?? .nan, threshold: parseNumber(thresholdText) ?? .nan)
            : nil
        return result
    }

    private var schedule: Binding<ScheduleDraft> {
        Binding(get: { draft.schedule ?? .standard }, set: { draft.schedule = $0 })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(loc("Name"), text: $draft.name, axis: .vertical)
                    TextField(loc("Strength, for example 500 mg"), text: $draft.strength, axis: .vertical)
                    Picker(loc("Form"), selection: $draft.form) {
                        ForEach(MedicationForm.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Toggle(loc("Take only as needed"), isOn: $asNeeded)
                }

                if !asNeeded {
                    ruleSection
                    timesSection
                    datesSection
                    alarmSection
                }

                stockSection

                Section(loc("Notes")) {
                    TextField(loc("Notes"), text: $draft.notes, axis: .vertical)
                        .lineLimit(3...)
                }

                if !result.problems.isEmpty {
                    Section {
                        ForEach(reasons, id: \.self) { reason in
                            Label(reason, systemImage: "exclamationmark.circle")
                        }
                    } header: {
                        Text(loc("Before you can save"))
                    }
                }
            }
            .navigationTitle(medication == nil ? loc("Add medicine") : loc("Edit medicine"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(loc("Cancel")) {
                        if result == original { dismiss() } else { confirmDiscard = true }
                    }
                    .confirmationDialog(
                        loc("Do you want to discard your changes?"), isPresented: $confirmDiscard, titleVisibility: .visible
                    ) {
                        Button(loc("Discard changes"), role: .destructive) { dismiss() }
                        Button(loc("Keep editing"), role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(loc("Save"), action: save)
                        .disabled(!result.problems.isEmpty || saving)
                }
            }
            .sheet(item: $timeEdit) { edit in
                TimeSheet(date: edit.time.pickerDate) { time in
                    var times = Set(schedule.wrappedValue.times)
                    if let old = edit.replacing { times.remove(old) }
                    times.insert(time)
                    schedule.wrappedValue.times = times.sorted()
                }
            }
            .saveErrorAlert($failed)
        }
        .interactiveDismissDisabled(result != original)
    }

    private var reasons: [String] {
        let problems = result.problems
        var reasons: [String] = []
        if problems.contains(.emptyName) { reasons.append(loc("Enter the medicine name.")) }
        if problems.contains(.noTimes) { reasons.append(loc("Add at least one time.")) }
        if problems.contains(.invalidRule) { reasons.append(loc("Choose at least one day.")) }
        if problems.contains(.invalidAmount) { reasons.append(loc("The amount must be more than zero.")) }
        if problems.contains(.endsBeforeStart) { reasons.append(loc("The end date is before the start date.")) }
        if problems.contains(.invalidStock) { reasons.append(loc("Enter the stock numbers, zero or more.")) }
        return reasons
    }

    private var alarmSection: some View {
        Section {
            Toggle(loc("Ring an alarm too"), isOn: $draft.isCritical)
                .onChange(of: draft.isCritical) { _, on in
                    if on { Task { await service.requestAlarmAuthorization() } }
                }
            if draft.isCritical && service.alarmAuthorization == .denied { AlarmDeniedWarning() }
        } footer: {
            Text(loc("For medicines you must not miss. The alarm sounds even in Silent mode or a Focus."))
        }
    }

    private var stockSection: some View {
        Section {
            Toggle(loc("Track stock"), isOn: $tracksStock)
            if tracksStock {
                numberField(loc("How many are left"), text: $countText)
                numberField(loc("Alert me at"), text: $thresholdText)
            }
        } footer: {
            if tracksStock { Text(loc("You are warned when this many or fewer are left.")) }
        }
    }

    /// Label upore rakha, jate boro text size-e-o kata na pore.
    private func numberField(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(title, text: text)
                .keyboardType(.decimalPad)
                .frame(minHeight: 44)
        }
    }

    // MARK: Section

    private enum RuleKind: CaseIterable {
        case daily, weekdays, everyNDays, cycle

        var title: String {
            switch self {
            case .daily: loc("Every day")
            case .weekdays: loc("Specific weekdays")
            case .everyNDays: loc("Every few days")
            case .cycle: loc("Cycle: days on and off")
            }
        }
    }

    private var currentKind: RuleKind {
        switch schedule.wrappedValue.rule {
        case .daily: .daily
        case .weekdays: .weekdays
        case .everyNDays: .everyNDays
        case .cycle: .cycle
        }
    }

    private var ruleKind: Binding<RuleKind> {
        Binding(get: { currentKind }, set: { kind in
            guard kind != currentKind else { return }
            let rule: ScheduleRule =
                switch kind {
                case .daily: .daily
                case .weekdays: .weekdays([])
                case .everyNDays: .everyNDays(2)
                case .cycle: .cycle(on: 21, off: 7)
                }
            schedule.wrappedValue.rule = rule
        })
    }

    private var ruleSection: some View {
        Section(loc("Repeat")) {
            Picker(loc("Repeat"), selection: ruleKind) {
                ForEach(RuleKind.allCases, id: \.self) { Text($0.title).tag($0) }
            }

            switch schedule.wrappedValue.rule {
            case .daily:
                EmptyView()
            case .weekdays(let days):
                ForEach(orderedWeekdays, id: \.self) { day in
                    Button {
                        schedule.wrappedValue.rule = .weekdays(days.symmetricDifference([day]))
                    } label: {
                        HStack {
                            Text(weekdayName(day))
                            Spacer()
                            if days.contains(day) { Image(systemName: "checkmark") }
                        }
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(days.contains(day) ? .isSelected : [])
                }
            case .everyNDays(let n):
                Stepper(
                    loc("Every \(n) days"),
                    value: Binding(get: { n }, set: { schedule.wrappedValue.rule = .everyNDays($0) }),
                    in: 1...365)
            case .cycle(let on, let off):
                Stepper(
                    loc("\(on) days on"),
                    value: Binding(get: { on }, set: { schedule.wrappedValue.rule = .cycle(on: $0, off: off) }),
                    in: 1...365)
                Stepper(
                    loc("\(off) days off"),
                    value: Binding(get: { off }, set: { schedule.wrappedValue.rule = .cycle(on: on, off: $0) }),
                    in: 1...365)
            }
        }
    }

    private var timesSection: some View {
        Section(loc("Times")) {
            ForEach(schedule.wrappedValue.times, id: \.self) { time in
                Button {
                    timeEdit = TimeEdit(time: time, replacing: time)
                } label: {
                    Label(time.text, systemImage: "clock")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                }
                .foregroundStyle(.primary)
                .accessibilityHint(loc("Changes this time"))
                .swipeActions {
                    Button(loc("Delete"), role: .destructive) {
                        schedule.wrappedValue.times.removeAll { $0 == time }
                    }
                }
            }
            Button(loc("Add time"), systemImage: "plus") {
                timeEdit = TimeEdit(time: TimeOfDay(hour: 20, minute: 0)!, replacing: nil)
            }
            .frame(minHeight: 44)
            Stepper(
                loc("Amount: \(schedule.wrappedValue.amount.formatted())"),
                value: schedule.amount, in: 0.5...100, step: 0.5)
        }
    }

    private var datesSection: some View {
        Section {
            DatePicker(loc("Start date"), selection: date(schedule.startDay), displayedComponents: .date)
            Toggle(
                loc("Set an end date"),
                isOn: Binding(
                    get: { schedule.wrappedValue.endDay != nil },
                    set: { on in
                        let start = schedule.wrappedValue.startDay
                        schedule.wrappedValue.endDay =
                            on ? max(start, LocalDay(.now, calendar: .doses())).adding(days: 7) : nil
                    }))
            if let end = schedule.wrappedValue.endDay {
                DatePicker(
                    loc("End date"),
                    selection: date(Binding(get: { end }, set: { schedule.wrappedValue.endDay = $0 })),
                    displayedComponents: .date)
            }
        }
    }

    private func date(_ day: Binding<LocalDay>) -> Binding<Date> {
        Binding(
            get: { day.wrappedValue.noon(in: .doses()) },
            set: { day.wrappedValue = LocalDay($0, calendar: .doses()) })
    }

    private func save() {
        saving = true
        let draft = result
        Task {
            do {
                if let medication {
                    try await service.update(medication, with: draft, original: original)
                } else {
                    try await service.add(draft)
                }
                dismiss()
            } catch {
                failed = true
                saving = false
            }
        }
    }
}

private struct TimeEdit: Identifiable {
    let id = UUID()
    let time: TimeOfDay
    let replacing: TimeOfDay?
}

/// Done chapar por-i list-e boshe, noile wheel ghorate ghorate row sort hoye jay.
private struct TimeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var date: Date
    let done: (TimeOfDay) -> Void

    var body: some View {
        NavigationStack {
            DatePicker(loc("Time"), selection: $date, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .navigationTitle(loc("Time"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(loc("Cancel")) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(loc("Done")) {
                            done(TimeOfDay(date))
                            dismiss()
                        }
                    }
                }
        }
        .presentationDetents([.medium, .large])
    }
}
