import SwiftData
import SwiftUI
import TrainingLoopCore

/// The "Session" sheet (PLAN, decision 31; DESIGN V3), short, as TrainingLoop's "New Session" (V16): ✕, the title,
/// ✓ in one row. A workout (one of the client's templates, a Library one copied to the client on ✓, or a new one made
/// right there; decision 47), the date, an optional time; a new session repeats on weekdays for 1–12 weeks as
/// separate sessions. Changes apply on ✓. Old sessions with a name only keep it.
struct ClientSessionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\Template.sortIndex), SortDescriptor(\Template.createdAt)])
    private var allTemplates: [Template]
    @Query private var links: [ClientTemplate]

    let client: Client
    /// Nil for a new session.
    let session: ClientSession?

    @State private var templateID: UUID?
    @State private var date: Date
    @State private var hasTime: Bool
    @State private var time: Date
    @State private var weekdays: Set<Int> = []
    @State private var weeks = 4
    @State private var limitReached = false
    @State private var templateLimitReached = false
    @State private var editing: Template?
    @State private var confirmingDelete = false
    @State private var preselected: Bool
    /// Deleting waits until the sheet is gone, so it never renders a deleted model.
    @State private var pendingDelete = false
    private let calendar = Calendar.current

    /// A new session on `day`.
    init(client: Client, day: CalendarDay) {
        self.client = client
        session = nil
        _date = State(initialValue: day.date(in: .current))
        _hasTime = State(initialValue: false)
        _time = State(initialValue: SessionFormat.date(ofMinute: 18 * 60))
        _preselected = State(initialValue: false)
    }

    /// Editing `session`.
    init(client: Client, session: ClientSession) {
        self.client = client
        self.session = session
        _templateID = State(initialValue: session.templateID)
        _date = State(initialValue: session.day.date(in: .current))
        _hasTime = State(initialValue: session.minuteOfDay != nil)
        _time = State(initialValue: SessionFormat.date(ofMinute: session.minuteOfDay ?? 18 * 60))
        _preselected = State(initialValue: true)
    }

    var body: some View {
        let choices = TemplateChoices(places: TemplatePlaces(links: links), templates: allTemplates,
                                      clientID: client.id)
        let days = plannedDays
        NavigationStack {
            Form {
                Section {
                    // Own list, not a `Picker`: in a navigation-link picker section headers render as rows.
                    NavigationLink {
                        SessionTemplateList(choices: choices, client: client, selection: $templateID)
                    } label: {
                        LabeledContent("Workout", value: selectedName(choices))
                    }
                    if let template = choices.client.first(where: { $0.id == templateID }) {
                        let count = context.sessions(of: client.id).count { $0.templateID == template.id }
                        Button { editing = template } label: {
                            LabeledContent {
                                if count > 0 { Text("in \(count) sessions") }
                            } label: {
                                Label("Edit Exercises", systemImage: "pencil")
                            }
                        }
                    }
                } footer: {
                    if choices.isLibrary(templateID) {
                        Text("A copy will be added to the client’s templates.")
                    } else if choices.client.contains(where: { $0.id == templateID }) {
                        Text("Edits change the workout in every session it is in.")
                    }
                }
                Section {
                    DatePicker("Date", selection: $date, in: Self.sendableDates(calendar), displayedComponents: .date)
                    Toggle("Time", isOn: $hasTime)
                    if hasTime {
                        DatePicker("Start Time", selection: $time, displayedComponents: .hourAndMinute)
                    }
                }
                if session == nil {
                    Section {
                        SessionWeekdayChips(selection: $weekdays, calendar: calendar)
                        if !weekdays.isEmpty {
                            Stepper(value: $weeks, in: 1...Schedule.maxRepeatWeeks) {
                                LabeledContent("Weeks", value: weeks.formatted())
                            }
                        }
                    } header: {
                        Text("Repeat")
                    } footer: {
                        if !weekdays.isEmpty, let last = days.last {
                            Text("There will be \(days.count) sessions, until \(SessionFormat.day(last)). Each can be changed on its own.")
                        }
                    }
                } else {
                    Section {
                        Button("Delete Session", role: .destructive) { confirmingDelete = true }
                            .confirmationDialog("Delete this session?", isPresented: $confirmingDelete,
                                                titleVisibility: .visible) {
                                Button("Delete", role: .destructive) {
                                    pendingDelete = true
                                    dismiss()
                                }
                            } message: {
                                if session?.sentAt != nil {
                                    Text("It was sent already. The client keeps it until they delete it themselves.")
                                }
                            }
                    }
                }
            }
            // The first template is the likely choice. Once: onAppear runs again on the way back from the list.
            .onAppear {
                guard !preselected else { return }
                preselected = true
                templateID = choices.client.first?.id
            }
            .navigationTitle(session == nil ? "New Session" : "Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(session == nil ? "Add" : "Done", systemImage: "checkmark") { save(days, choices) }
                        .disabled(days.isEmpty || (templateID == nil && !keepsName))
                }
            }
            .onDisappear {
                guard pendingDelete, let session else { return }
                pendingDelete = false
                context.delete(session)
                context.saveOrReport()
            }
            .templateLimitAlert(isPresented: $templateLimitReached)
            .sheet(item: $editing) { TemplateEditorView(template: $0) }
            .alert("Session limit reached", isPresented: $limitReached) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("A client can have up to \(Schedule.maxSessions) sessions. Delete old ones to add new ones.")
            }
        }
    }

    /// The session's template when it is no longer the client's (deleted, or from another device not synced yet):
    /// kept, so editing the date does not drop it.
    private func missingTemplateID(_ choices: TemplateChoices) -> UUID? {
        guard let id = session?.templateID, !choices.client.contains(where: { $0.id == id }) else { return nil }
        return id
    }

    /// The days a link can carry (`ShipmentCodec.years`).
    static func sendableDates(_ calendar: Calendar) -> ClosedRange<Date> {
        let first = calendar.date(from: DateComponents(year: ShipmentCodec.years.lowerBound, month: 1, day: 1))!
        let last = calendar.date(from: DateComponents(year: ShipmentCodec.years.upperBound, month: 12, day: 31))!
        return first...last
    }

    private func selectedName(_ choices: TemplateChoices) -> String {
        if let template = (choices.client + choices.library).first(where: { $0.id == templateID }) { return template.name }
        if templateID != nil, templateID == missingTemplateID(choices) {
            return String(localized: "\(session?.name ?? "") (unavailable)")
        }
        if keepsName, let session { return session.name }
        return String(localized: "Choose")
    }

    /// An old session with a name only (before decision 47) and no workout picked since: saved as it was.
    private var keepsName: Bool { templateID == nil && session != nil && session?.templateID == nil }

    private var plannedDays: [CalendarDay] {
        let start = CalendarDay(date, calendar: calendar)
        let days = session == nil
            ? ClientSchedule.plannedDays(from: start, weekdays: weekdays, weeks: weeks, calendar: calendar) : [start]
        return days.filter { ShipmentCodec.years.contains($0.year) }
    }

    private func save(_ days: [CalendarDay], _ choices: TemplateChoices) {
        if session == nil,
           !ClientSchedule.hasRoom(for: days.count, existing: context.sessions(of: client.id).count) {
            limitReached = true
            return
        }
        var template = choices.client.first { $0.id == templateID }
        if template == nil, let original = choices.library.first(where: { $0.id == templateID }) {
            // Copied only now, so a cancelled sheet leaves nothing behind.
            guard let copy = context.copy(original, to: .client(client.id)) else {
                templateLimitReached = true
                return
            }
            template = copy
            templateID = copy.id
        }
        let kept = missingTemplateID(choices).flatMap { $0 == templateID ? $0 : nil }
        let title = template?.name ?? session?.name ?? ""
        let minute = hasTime ? SessionFormat.minute(of: time, calendar: calendar) : nil
        if let session {
            session.day = days.first ?? session.day
            session.minuteOfDay = minute
            session.templateID = template?.id ?? kept
            session.name = title
            session.updatedAt = .now
        } else {
            for day in days {
                context.insert(ClientSession(clientID: client.id, day: day, minuteOfDay: minute, name: title,
                                             templateID: template?.id))
            }
        }
        context.saveOrReport()
        dismiss()
    }

}

/// The Session sheet's workout list (DESIGN V3): "New Workout", the client's templates, then the Library.
/// A tap picks and goes back; a new workout becomes the client's template and is picked.
private struct SessionTemplateList: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let choices: TemplateChoices
    let client: Client
    @Binding var selection: UUID?
    @State private var creating = false
    @State private var created = false
    @State private var limitReached = false

    var body: some View {
        List {
            Section {
                Button("New Workout", systemImage: "plus") {
                    if context.hasRoom(in: .client(client.id)) { creating = true } else { limitReached = true }
                }
            }
            if !choices.client.isEmpty {
                Section(client.name) {
                    ForEach(choices.client) { row($0.name, id: $0.id) }
                }
            }
            if !choices.library.isEmpty {
                Section {
                    ForEach(choices.library) { row($0.name, id: $0.id) }
                } header: {
                    Text("Library")
                } footer: {
                    Text("The client gets their own copy: change weights and reps in it.")
                }
            }
        }
        .navigationTitle("Workout")
        .navigationBarTitleDisplayMode(.inline)
        .templateLimitAlert(isPresented: $limitReached)
        .sheet(isPresented: $creating, onDismiss: { if created { dismiss() } }) {
            TemplateEditorView(template: nil) { template in
                context.put(template, in: .client(client.id))
                selection = template.id
                created = true
            }
        }
    }

    private func row(_ name: String, id: UUID?) -> some View {
        Button {
            selection = id
            dismiss()
        } label: {
            HStack {
                Text(name).foregroundStyle(Color.primary)
                Spacer()
                if selection == id {
                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor).fontWeight(.semibold)
                }
            }
        }
        .accessibilityAddTraits(selection == id ? .isSelected : [])
    }
}

/// Mo … Su as toggles, from the locale's first weekday (as TrainingLoop's "New Session").
private struct SessionWeekdayChips: View {
    @Binding var selection: Set<Int>
    let calendar: Calendar

    var body: some View {
        let symbols = SessionWeekdays.short(calendar)
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { index in
                // `Calendar` weekdays: 1 = Sunday.
                let weekday = (calendar.firstWeekday - 1 + index) % 7 + 1
                let isOn = selection.contains(weekday)
                Button {
                    if isOn { selection.remove(weekday) } else { selection.insert(weekday) }
                } label: {
                    Text(symbols.indices.contains(index) ? symbols[index] : "")
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .foregroundStyle(isOn ? Color.white : Color.primary)
                        .background(isOn ? Color.accentColor : Color(.tertiarySystemFill), in: .capsule)
                }
                // Borderless: in a form row, plain buttons all fire on one tap.
                .buttonStyle(.borderless)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(.vertical, 2)
    }
}

enum SessionWeekdays {
    /// "Mo Tu …", from the locale's first day of the week.
    static func short(_ calendar: Calendar) -> [String] {
        let symbols = calendar.shortStandaloneWeekdaySymbols
        guard symbols.count == 7 else { return [] }
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first]).map(\.capitalizedFirst)
    }
}
