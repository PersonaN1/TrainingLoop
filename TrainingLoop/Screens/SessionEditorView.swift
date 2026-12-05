import SwiftData
import SwiftUI
import TrainingLoopCore

/// "New Session" (DESIGN V16): template or a name, date, optional time, repeat on weekdays for 1–12
/// weeks. A repeat makes separate sessions, no series (SPEC D26).
struct SessionEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\Template.sortIndex), SortDescriptor(\Template.createdAt)])
    private var templates: [Template]

    @State private var templateID: UUID?
    @State private var name = ""
    @State private var date: Date
    @State private var hasTime = false
    @State private var time = Session.date(ofMinute: 18 * 60)
    @State private var weekdays: Set<Int> = []
    @State private var weeks = 4
    @State private var limitReached = false
    @State private var preselected = false
    /// A past day with a workout: "Count it?" before closing (SPEC D26).
    @State private var countCandidate: (session: Session, workout: Workout)?
    private let calendar = Calendar.current

    init(day: CalendarDay) {
        _date = State(initialValue: day.date(in: .current))
    }

    var body: some View {
        let days = plannedDays
        NavigationStack {
            Form {
                Section {
                    TemplatePicker(templateID: $templateID, templates: templates)
                    if templateID == nil {
                        TextField("Name", text: $name)
                            .onChange(of: name) { name = String(name.prefix(Limits.maxNameLength)) }
                    }
                } footer: {
                    if templateID == nil {
                        Text("Without a template, Start begins a free workout under this name.")
                    }
                }
                Section {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    Toggle("Time", isOn: $hasTime)
                    if hasTime {
                        DatePicker("Start Time", selection: $time, displayedComponents: .hourAndMinute)
                    }
                }
                Section {
                    WeekdayChips(selection: $weekdays, calendar: calendar)
                    if !weekdays.isEmpty {
                        Stepper(value: $weeks, in: 1...Schedule.maxRepeatWeeks) {
                            LabeledContent("Weeks", value: weeks.formatted())
                        }
                    }
                } header: {
                    Text("Repeat")
                } footer: {
                    if !weekdays.isEmpty, let last = days.last {
                        Text("There will be \(days.count) sessions, until \(CalendarFormat.day(last)). Each can be changed on its own.")
                    }
                }
            }
            // The first template is the likely choice; "No Template" is one tap away.
            // Once: onAppear runs again on the way back from the template list.
            .onAppear {
                guard !preselected else { return }
                preselected = true
                templateID = templates.first?.id
            }
            .navigationTitle("New Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", systemImage: "checkmark") { save(days) }
                        .disabled(days.isEmpty || (templateID == nil && trimmedName.isEmpty))
                }
            }
            .alert("Session limit reached", isPresented: $limitReached) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("You can keep up to \(Schedule.maxSessions) sessions. Delete old ones to add new ones.")
            }
            .alert("Count the workout for this session?",
                   isPresented: Binding(get: { countCandidate != nil }, set: { if !$0 { countCandidate = nil } }),
                   presenting: countCandidate) { candidate in
                Button("Count") {
                    candidate.workout.sessionID = candidate.session.id
                    context.saveOrReport()
                    dismiss()
                }
                Button("Not Now", role: .cancel) { dismiss() }
            } message: { candidate in
                Text("“\(candidate.workout.name)” was done that day.")
            }
        }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The chosen day, or the days of the repeat.
    private var plannedDays: [CalendarDay] {
        let start = CalendarDay(date, calendar: calendar)
        guard !weekdays.isEmpty else { return [start] }
        return Schedule.repeatDays(from: start, weekdays: weekdays, weeks: weeks, calendar: calendar)
    }

    private func save(_ days: [CalendarDay]) {
        guard context.sessionCount() + days.count <= Schedule.maxSessions else {
            limitReached = true
            return
        }
        let template = templates.first { $0.id == templateID }
        let minute = hasTime ? Session.minute(of: time) : nil
        let created = days.map { day in
            let session = Session(day: day, minuteOfDay: minute, name: template?.name ?? trimmedName,
                                  templateID: template?.id)
            context.insert(session)
            return session
        }
        context.saveOrReport()
        // One session on a past day where a workout was saved: offer to count it.
        let today = CalendarDay(.now, calendar: calendar)
        if created.count == 1, let session = created.first, session.day < today,
           let workout = context.unlinkedWorkouts(on: session.day).first {
            countCandidate = (session, workout)
        } else {
            dismiss()
        }
    }
}

/// Mo … Su as toggles, starting on the locale's first weekday.
private struct WeekdayChips: View {
    @Binding var selection: Set<Int>
    let calendar: Calendar

    var body: some View {
        let symbols = WeekdaySymbols.short(calendar)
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
