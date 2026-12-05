import SwiftData
import SwiftUI
import TrainingLoopCore

/// A finished workout from History: totals, note, exercises and their sets, editing and "Repeat"
/// (SPEC D16, DESIGN V9).
struct WorkoutRecordView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(WorkoutController.self) private var workouts
    @Query private var allExercises: [Exercise]
    let workout: Workout
    let delete: () -> Void
    @State private var confirmingDelete = false
    @State private var editing = false
    @State private var choosingSession = false

    var body: some View {
        // A deleted model must not be read; the screen is about to close anyway.
        if workout.isDeleted || workout.modelContext == nil {
            Color.clear
        } else {
            content
        }
    }

    private var content: some View {
        let lookup = ExerciseLookup(allExercises)
        return List {
            Section {
                LabeledContent("Started", value: workout.startedAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Duration", value: HistoryFormat.duration(workout.durationSeconds))
                LabeledContent("Volume", value: HistoryFormat.volume(workout.totalVolumeKg, unit: settings.weightUnit))
                LabeledContent("Sets", value: workout.totalSets.formatted())
                if workout.recordCount > 0 {
                    LabeledContent("New Records", value: "🏆 \(workout.recordCount.formatted())")
                }
            }
            .monospacedDigit()
            SessionLinkSection(workout: workout, choosing: $choosingSession)
            if !workout.note.isEmpty {
                Section("Note") {
                    Text(workout.note)
                }
            }
            ForEach(Array(workout.entryGroups.enumerated()), id: \.offset) { _, group in
                if group.count > 1 {
                    Section {
                        ForEach(group) { entryRows($0, lookup: lookup) }
                    } header: {
                        Text("Superset")
                    }
                    .listRowBackground(SupersetRowBackground())
                } else if let entry = group.first {
                    Section {
                        entryRows(entry, lookup: lookup)
                    }
                }
            }
            Section {
                Button("Repeat Workout", systemImage: "arrow.clockwise") {
                    workouts.repeatWorkout(workout, context: context)
                }
                .disabled(workouts.workout != nil)
            } footer: {
                if workouts.workout != nil {
                    Text("Finish the current workout to start this one again.")
                }
            }
        }
        .navigationTitle(workout.name)
        .sheet(isPresented: $editing) {
            TemplateEditorView(record: workout)
        }
        .sheet(isPresented: $choosingSession) {
            SessionLinkPicker(workout: workout)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit", systemImage: "pencil") { editing = true }
            }
            // Separate buttons, not one glass capsule (iOS 26), as elsewhere in the app.
            if #available(iOS 26, *) {
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Repeat Workout", systemImage: "arrow.clockwise") {
                        workouts.repeatWorkout(workout, context: context)
                    }
                    .disabled(workouts.workout != nil)
                    ShareTextButton(text: TextExport(exercises: allExercises, unit: settings.weightUnit)
                        .workout(workout.exported))
                    Button("Delete", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
                .confirmationDialog("Delete this workout?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) {
                        delete()
                    }
                } message: {
                    Text("Its sets leave the exercise statistics.")
                }
            }
        }
    }

    @ViewBuilder
    private func entryRows(_ entry: WorkoutEntry, lookup: ExerciseLookup) -> some View {
        HStack(spacing: 6) {
            Text(lookup.name(entry.exerciseID)).font(.headline)
            if lookup[entry.exerciseID]?.bySide == true { BothSidesBadge() }
        }
        let sets = (entry.sets ?? []).sorted { $0.order < $1.order }
        if sets.isEmpty {
            Text("No sets done").foregroundStyle(.secondary)
        }
        ForEach(Array(sets.enumerated()), id: \.offset) { index, set in
            SetLine(number: index + 1, set: set.planned, weighted: set.weightKg != nil, lastWeightKnown: false,
                    unit: settings.weightUnit)
        }
        if !entry.note.isEmpty {
            Label(entry.note, systemImage: "text.bubble")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

/// "Session · from Coach · moved from Fri, 4 Dec" under the totals; a tap shows the day in the
/// Calendar. Counting by hand: "Count for a Session" (open ones within a week) and "Don't Count"
/// (SPEC D26, DESIGN V16).
private struct SessionLinkSection: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router: AppRouter?
    let workout: Workout
    /// Owned by the screen: a sheet on a list section is lost when its rows change, which ate the
    /// first tap right after "Don't Count".
    @Binding var choosing: Bool

    var body: some View {
        let session = linkedSession
        Section {
            if let session {
                Button {
                    router?.show(session.day)
                } label: {
                    LabeledContent {
                        Text(detail(session))
                            .foregroundStyle(isMoved(session) ? Color.planPartial : Color.secondary)
                    } label: {
                        Text("Session: \(context.sessionTitle(session))")
                            .foregroundStyle(Color.primary)
                    }
                }
                .disabled(router == nil)
                Button("Don't Count", systemImage: "minus.circle") {
                    workout.sessionID = nil
                    context.saveOrReport()
                }
            } else if !context.linkCandidates(for: workout).isEmpty {
                Button("Count for a Session", systemImage: "calendar.badge.checkmark") { choosing = true }
            }
        }
    }

    private var day: CalendarDay { CalendarDay(workout.startedAt, calendar: .current) }

    private var linkedSession: Session? {
        guard let id = workout.sessionID else { return nil }
        return try? context.fetch(FetchDescriptor<Session>(predicate: #Predicate { $0.id == id })).first
    }

    private func isMoved(_ session: Session) -> Bool { session.day != day }

    /// "from Coach · moved from Fri, 4 Dec", or the session's day when it is this one's.
    private func detail(_ session: Session) -> String {
        var parts: [String] = []
        if let coach = session.coachName, !coach.isEmpty { parts.append(String(localized: "from \(coach)")) }
        parts.append(isMoved(session)
                     ? String(localized: "moved from \(CalendarFormat.day(session.day))")
                     : CalendarFormat.day(session.day))
        return parts.joined(separator: " · ")
    }
}

/// "Count for a Session": open sessions within a week of the workout.
private struct SessionLinkPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let workout: Workout

    var body: some View {
        NavigationStack {
            List(context.linkCandidates(for: workout)) { candidate in
                Button {
                    workout.sessionID = candidate.id
                    context.saveOrReport()
                    dismiss()
                } label: {
                    LabeledContent(context.sessionTitle(candidate), value: CalendarFormat.day(candidate.day))
                        .foregroundStyle(Color.primary)
                }
            }
            .navigationTitle("Count for a Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private extension ModelContext {
    /// Sessions not yet done within a week of the workout (SPEC D26).
    func linkCandidates(for workout: Workout) -> [Session] {
        let calendar = Calendar.current
        let day = CalendarDay(workout.startedAt, calendar: calendar)
        let near = sessions(from: day.adding(days: -7, calendar: calendar), to: day.adding(days: 7, calendar: calendar))
        let linked = Set(near.map(\.id).filter { id in
            ((try? fetchCount(FetchDescriptor<Workout>(predicate: #Predicate { $0.sessionID == id }))) ?? 0) > 0
        })
        let open = Schedule.linkCandidates(for: day, among: near.map { $0.scheduled(workoutDays: linked.contains($0.id) ? [$0.day] : []) },
                                           calendar: calendar)
        return open.compactMap { item in near.first { $0.id == item.id } }
    }

    /// The template's current name, or the session's own when it has none (or it was deleted).
    func sessionTitle(_ session: Session) -> String {
        guard let id = session.templateID,
              let template = try? fetch(FetchDescriptor<Template>(predicate: #Predicate { $0.id == id })).first
        else { return session.name }
        return template.name
    }
}
