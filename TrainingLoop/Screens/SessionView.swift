import SwiftData
import SwiftUI
import TrainingLoopCore

/// A session from the calendar (DESIGN V16): date, time and template change right here — moving is
/// changing the date; the template's exercises read-only; Start pinned at the bottom.
struct SessionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Bindable var session: Session
    @Query private var sessions: [Session]
    @Query(filter: #Predicate<Workout> { !$0.isActive }) private var workouts: [Workout]
    @Query(sort: [SortDescriptor(\Template.sortIndex), SortDescriptor(\Template.createdAt)])
    private var templates: [Template]
    @Query private var allExercises: [Exercise]
    @State private var startRequest: Session?
    @State private var confirmingDelete = false
    @State private var confirmingDeleteFollowing = false
    /// Deleting waits until the screen is gone, so it never renders a deleted model.
    @State private var pendingDelete: [Session] = []

    var body: some View {
        if session.isDeleted || session.modelContext == nil {
            Color.clear
        } else {
            content
        }
    }

    private var content: some View {
        let snapshot = ScheduleSnapshot(sessions: sessions, workouts: workouts, templates: templates)
        let status = snapshot.status(of: session)
        let template = snapshot.template(of: session)
        let following = followingSessions(snapshot)
        return List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(snapshot.title(of: session))
                        .font(.title2.weight(.bold))
                    HStack(spacing: 6) {
                        SessionStatusIcon(status: status).font(.subheadline)
                        Text(subtitle(status, snapshot: snapshot))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
            }
            Section {
                DatePicker("Date", selection: dateBinding, displayedComponents: .date)
                Toggle("Time", isOn: hasTimeBinding)
                if session.minuteOfDay != nil {
                    DatePicker("Start Time", selection: timeBinding, displayedComponents: .hourAndMinute)
                }
                TemplatePicker(templateID: templateBinding, templates: templates)
                if session.templateID == nil || template == nil {
                    TextField("Name", text: nameBinding)
                        .disabled(session.templateID != nil)
                }
            } footer: {
                if session.templateID != nil && template == nil {
                    Text("The template was deleted. Start begins a free workout under this name; the session gets its template back when it returns.")
                }
            }
            if let template {
                composition(template)
            }
            Section {
                Button("Delete Session", role: .destructive) { confirmingDelete = true }
                    .confirmationDialog("Delete this session?", isPresented: $confirmingDelete,
                                        titleVisibility: .visible) {
                        Button("Delete", role: .destructive) { delete([session]) }
                    } message: {
                        Text("Workouts in History stay.")
                    }
                if !following.isEmpty {
                    Button("Delete This and Following", role: .destructive) { confirmingDeleteFollowing = true }
                        .confirmationDialog("Delete \(following.count + 1) sessions?",
                                            isPresented: $confirmingDeleteFollowing, titleVisibility: .visible) {
                            Button("Delete", role: .destructive) { delete([session] + following) }
                        } message: {
                            Text("This one and the next ones on \(weekdayName) with the same template. Workouts in History stay.")
                        }
                }
            }
        }
        .navigationTitle(CalendarFormat.day(session.day))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if !status.isDone {
                Button {
                    startRequest = session
                } label: {
                    Label("Start", systemImage: "play.fill")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity, minHeight: 34)
                }
                .buttonStyle(.borderedProminent)
                .padding()
            }
        }
        .sessionStart($startRequest)
        .onDisappear {
            guard !pendingDelete.isEmpty else { return }
            context.deleteSessions(pendingDelete)
            pendingDelete = []
        }
    }

    private func delete(_ sessions: [Session]) {
        pendingDelete = sessions
        dismiss()
    }

    private func subtitle(_ status: SessionStatus, snapshot: ScheduleSnapshot) -> String {
        var parts: [String] = []
        if let coach = session.coachName, !coach.isEmpty { parts.append(String(localized: "from \(coach)")) }
        parts.append(CalendarFormat.status(status, workoutDay: snapshot.workoutDay(of: session))
                     ?? String(localized: "planned"))
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func composition(_ template: Template) -> some View {
        let definition = template.definition
        let lookup = ExerciseLookup(allExercises)
        Section {
            ForEach(definition.exercises) { exercise in
                HStack {
                    Text(lookup.name(exercise.exerciseID)).lineLimit(1)
                    Spacer()
                    Text(SetsSummary(exercise.sets).cardText)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            if definition.exercises.isEmpty {
                Text("No exercises").foregroundStyle(.secondary)
            }
        } header: {
            if let minutes = definition.estimatedMinutes {
                Text("Exercises · ~\(minutes) min")
            } else {
                Text("Exercises")
            }
        }
    }

    /// "Delete this and following": later sessions on the same weekday with the same template (or,
    /// without one, the same name) that haven't been done (SPEC D26).
    private func followingSessions(_ snapshot: ScheduleSnapshot) -> [Session] {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: session.day.date(in: calendar))
        return sessions.filter { other in
            other.id != session.id && other.day > session.day
                && other.templateID == session.templateID
                && (session.templateID != nil || other.name == session.name)
                && calendar.component(.weekday, from: other.day.date(in: calendar)) == weekday
                && !snapshot.status(of: other).isDone
        }
    }

    private var weekdayName: String {
        session.day.date(in: .current).formatted(.dateTime.weekday(.wide))
    }

    // MARK: Bindings: every change marks the session edited, for merging copies (TECH T13).

    private var dateBinding: Binding<Date> {
        Binding(get: { session.day.date(in: .current) },
                set: { session.day = CalendarDay($0, calendar: .current) })
    }

    private var hasTimeBinding: Binding<Bool> {
        Binding(get: { session.minuteOfDay != nil },
                set: { on in session.edit { $0.minuteOfDay = on ? 18 * 60 : nil } })
    }

    private var timeBinding: Binding<Date> {
        Binding(get: { Session.date(ofMinute: session.minuteOfDay ?? 0) },
                set: { date in session.edit { $0.minuteOfDay = Session.minute(of: date) } })
    }

    private var templateBinding: Binding<UUID?> {
        Binding(get: { session.templateID }, set: { id in
            let current = templates.first { $0.id == session.templateID }
            session.edit {
                // Without a template the session keeps the name it showed.
                if let current { $0.name = current.name }
                $0.templateID = id
                if let id, let chosen = templates.first(where: { $0.id == id }) { $0.name = chosen.name }
            }
        })
    }

    private var nameBinding: Binding<String> {
        Binding(get: { session.name }, set: { name in session.edit { $0.name = String(name.prefix(Limits.maxNameLength)) } })
    }
}

/// Template or "No Template"; a deleted template the session still remembers shows as such.
struct TemplatePicker: View {
    @Binding var templateID: UUID?
    let templates: [Template]

    var body: some View {
        Picker("Template", selection: $templateID) {
            Text("No Template").tag(UUID?.none)
            if let templateID, !templates.contains(where: { $0.id == templateID }) {
                Text("Template deleted").tag(UUID?.some(templateID))
            }
            ForEach(templates) { template in
                Text(template.name).tag(UUID?.some(template.id))
            }
        }
        .pickerStyle(.navigationLink)
    }
}
