import SwiftData
import SwiftUI
import TrainingLoopCore

/// Template editor sheet (SPEC D3–D5, DESIGN V6): works on a copy, writes only on Done.
/// The same sheet edits a workout in History or adds one by hand (D16): then it has the start, length
/// and note, and no rest, and an empty weight means no weight. Coach shares this file and edits templates only:
/// a record comes in as an `EditedRecord`, made from a `Workout` in RecordEditing.swift.
struct TemplateEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Query private var allExercises: [Exercise]

    /// nil creates a new template.
    let template: Template?
    /// The record being edited or added; nil for a template.
    private let record: EditedRecord?
    private var isRecord: Bool { record != nil }
    /// Called with a new template once it is in the store; Coach links it to a client.
    private let onCreate: (Template) -> Void
    private let originalName: String
    private let original: TemplateDefinition
    private let originalStart: Date
    private let originalDuration: Int
    private let originalNote: String
    /// A record's exercise comments by the draft's exercise IDs (D7); empty for a template.
    private let originalExerciseNotes: [UUID: String]

    @State private var name: String
    @State private var startedAt: Date
    @State private var durationSeconds: Int
    @State private var note: String
    @State private var exerciseNotes: [UUID: String]
    @State private var editingDuration = false
    /// While any text is typed the bottom panel hides: over the keyboard it would cover the field.
    @FocusState private var textFocused: TextFocus?
    @State private var draft: TemplateDefinition
    @State private var editMode = EditMode.inactive
    @State private var selection = Set<UUID>()
    @State private var picker: PickerTarget?
    @State private var setEditing: SetEditing?
    @State private var restEditing: RestEditing?
    @State private var mergeError: TemplateDefinition.MergeError?
    @State private var confirmingDiscard = false
    @State private var weightHistory = Set<UUID>()

    /// `name` starts a new template with it (Coach: a session's name becomes its template's).
    init(template: Template?, name: String = "", onCreate: @escaping (Template) -> Void = { _ in }) {
        self.init(template: template, record: nil, onCreate: onCreate)
        if template == nil, !name.isEmpty { _name = State(initialValue: name) }
    }

    init(record: EditedRecord) {
        self.init(template: nil, record: record, onCreate: { _ in })
    }

    private init(template: Template?, record: EditedRecord?, onCreate: @escaping (Template) -> Void) {
        self.template = template
        self.record = record
        self.onCreate = onCreate
        let definition = record?.definition ?? template?.definition ?? TemplateDefinition()
        originalName = record?.name ?? template?.name ?? ""
        original = definition
        originalStart = record?.startedAt ?? .now
        originalDuration = record?.durationSeconds ?? 0
        originalNote = record?.note ?? ""
        _name = State(initialValue: originalName)
        _draft = State(initialValue: definition)
        _startedAt = State(initialValue: originalStart)
        _durationSeconds = State(initialValue: originalDuration)
        _note = State(initialValue: originalNote)
        let notes = record?.exerciseNotes ?? [:]
        originalExerciseNotes = notes
        _exerciseNotes = State(initialValue: notes)
    }

    private var hasChanges: Bool {
        // A template has no start or duration: `originalStart` is `.now` again on every rebuild of the view.
        name != originalName || draft != original
            || isRecord && (startedAt != originalStart || durationSeconds != originalDuration || note != originalNote
                || exerciseNotes.filter { !$0.value.isEmpty } != originalExerciseNotes)
    }

    private var namePrompt: Text {
        isRecord ? Text(originalName.isEmpty ? String(localized: "Free Workout") : originalName) : Text("New Workout")
    }
    private var lookup: ExerciseLookup { ExerciseLookup(allExercises) }

    var body: some View {
        NavigationStack {
            // Rows are picked only in Select mode: else a tap beside a comment picks the whole exercise.
            List(selection: editMode.isEditing ? $selection : nil) {
                Section {
                    // An empty name falls back to "New Workout" on save, as the prompt shows.
                    TextField("Name", text: $name, prompt: namePrompt)
                        .submitLabel(.done)
                        .focused($textFocused, equals: .name)
                        .nameLimit($name)
                }
                if isRecord && !editMode.isEditing {
                    recordSection
                }
                if editMode.isEditing {
                    reorderSection
                } else {
                    ForEach(draft.items) { item in
                        itemSection(item)
                    }
                }
                if draft.items.isEmpty {
                    Section {
                        Text(isRecord ? "Add the exercises you did, then their sets."
                                      : "Add exercises from the catalog. Sets and rest can be changed for each one.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .environment(\.editMode, $editMode)
            .safeAreaInset(edge: .bottom) {
                // Over the keyboard the panel would cover half the screen and the field typed in.
                if textFocused == nil { bottomPanel }
            }
            .keyboardDismissButton()
            .navigationTitle("Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasChanges { confirmingDiscard = true } else { dismiss() }
                    }
                    .confirmationDialog("Discard changes?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                        Button("Discard Changes", role: .destructive) { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { save() }
                        .fontWeight(.semibold)
                        .disabled(draft.items.isEmpty)
                }
            }
            .sheet(item: $picker) { target in
                ExercisePickerView(mode: target.mode) { apply(target, picked: $0) }
            }
            .sheet(item: $setEditing) { editing in
                setSheet(editing)
            }
            .sheet(isPresented: $editingDuration) {
                DurationSheet(title: String(localized: "Duration"), seconds: durationSeconds, range: 60...(9 * 3600 + 59 * 60),
                              style: .hoursMinutes) { durationSeconds = $0 }
            }
            .sheet(item: $restEditing) { editing in
                DurationSheet(title: editing.title, seconds: restSeconds(editing.kind), range: 0...600) {
                    setRest(editing.kind, seconds: $0)
                }
            }
            .alert(String(localized: "Can't merge these exercises"),
                   isPresented: Binding(get: { mergeError != nil }, set: { if !$0 { mergeError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(mergeErrorMessage)
            }
        }
        .interactiveDismissDisabled(hasChanges)
        .task(id: draft.exerciseIDs) {
            weightHistory = context.exerciseIDsWithWeightHistory(among: Set(draft.exerciseIDs))
        }
    }

    // MARK: Sections

    /// When and how long, and the note (D16, D19).
    private var recordSection: some View {
        Section {
            DatePicker("Started", selection: $startedAt, in: ...Date.now)
            Button { editingDuration = true } label: {
                LabeledContent("Duration", value: HistoryFormat.duration(durationSeconds))
                    .monospacedDigit()
            }
            .tint(.primary)
            TextField("Note", text: $note, axis: .vertical)
                .lineLimit(1...5)
                .focused($textFocused, equals: .note)
                .noteLimit($note)
        }
    }

    @ViewBuilder
    private func itemSection(_ item: TemplateItem) -> some View {
        switch item {
        case .exercise(let exercise):
            Section {
                exerciseRows(exercise, inSuperset: false)
            }
        case .superset(let superset):
            Section {
                ForEach(superset.exercises) { exercise in
                    exerciseRows(exercise, inSuperset: true)
                }
                if !isRecord {
                    restRow("Rest Within Round", seconds: superset.restWithinSeconds,
                            editing: RestEditing(kind: .within(superset.id)))
                    restRow("Rest After Round", seconds: superset.restAfterSeconds,
                            editing: RestEditing(kind: .after(superset.id)))
                }
            } header: {
                HStack {
                    Text("Superset")
                    Spacer()
                    Menu {
                        Button("Add Exercises", systemImage: "plus") { picker = .addToSuperset(superset.id) }
                        Button("Split Superset", systemImage: "rectangle.split.1x2") {
                            withAnimation { draft.splitSuperset(superset.id) }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle").imageScale(.large)
                    }
                    .textCase(nil)
                    .accessibilityLabel("Superset Options")
                }
            }
            .listRowBackground(SupersetRowBackground())
        }
    }

    @ViewBuilder
    private func exerciseRows(_ item: TemplateExercise, inSuperset: Bool) -> some View {
        let exercise = lookup[item.exerciseID]
        HStack {
            Text(lookup.name(item.exerciseID)).font(.headline)
            if exercise?.bySide == true { BothSidesBadge() }
            Spacer()
            Menu {
                Button("Replace", systemImage: "arrow.left.arrow.right") { picker = .replace(item.id) }
                Button("Duplicate", systemImage: "plus.square.on.square") {
                    withAnimation { draft.duplicateExercise(item.id) }
                }
                if inSuperset {
                    Button("Remove from Superset", systemImage: "arrow.down.right.square") {
                        withAnimation { draft.takeOutOfSuperset(item.id) }
                    }
                }
                Button("Delete", systemImage: "trash", role: .destructive) {
                    withAnimation { draft.removeExercise(item.id) }
                }
            } label: {
                Image(systemName: "ellipsis.circle").imageScale(.large)
            }
            .accessibilityLabel("Exercise Options")
        }
        ForEach(Array(item.sets.enumerated()), id: \.offset) { index, set in
            Button {
                setEditing = SetEditing(exerciseID: item.id, index: index)
            } label: {
                SetLine(number: index + 1, set: set, weighted: exercise?.weighted ?? (set.weightKg != nil),
                        lastWeightKnown: lastWeightKnown(item), unit: settings.weightUnit)
            }
            .tint(.primary)
            .deleteDisabled(item.sets.count == 1)
        }
        .onDelete { offsets in
            draft.updateExercise(item.id) { exercise in
                guard exercise.sets.count > offsets.count else { return }
                exercise.sets.remove(atOffsets: offsets)
            }
        }
        // Copies the last set (SPEC D4), so a pyramid only needs the changed value.
        Button("Add Set", systemImage: "plus") {
            draft.updateExercise(item.id) { exercise in
                exercise.sets.append(exercise.sets.last ?? .default(for: measure(of: exercise)))
            }
        }
        if isRecord {
            // As under "Add Set" during a workout (D7).
            TextField("Comment", text: Binding(get: { exerciseNotes[item.id] ?? "" },
                                               set: { exerciseNotes[item.id] = $0.cappedNote }),
                      axis: .vertical)
                .font(.subheadline)
                .lineLimit(1...6)
                .focused($textFocused, equals: .comment(item.id))
        }
        if !inSuperset && !isRecord {
            restRow("Rest", seconds: item.restSeconds, editing: RestEditing(kind: .exercise(item.id)))
        }
    }

    private func restRow(_ title: LocalizedStringKey, seconds: Int, editing: RestEditing) -> some View {
        Button { restEditing = editing } label: {
            LabeledContent(title, value: TemplateFormat.duration(seconds))
                .monospacedDigit()
        }
        .tint(.primary)
    }

    /// Select mode: one row per exercise, with a stripe on superset ones, to reorder and to merge (DESIGN V6).
    private var reorderSection: some View {
        Section {
            ForEach(FlatExerciseRow.rows(draft.items, id: \.id, isSuperset: \.isSuperset, exercises: \.exercises),
                    id: \.exercise.id) { row in
                let exercise = row.exercise
                HStack {
                    Text(lookup.name(exercise.exerciseID))
                    Spacer()
                    Text(SetsSummary(exercise.sets).cardText)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .listRowBackground(row.background)
                .deleteDisabled(true)
                .id(row.listID)
                .tag(exercise.id)
            }
            .onMove { draft.moveExercises(fromOffsets: $0, toOffset: $1) }
        } footer: {
            Text("Select neighbouring exercises to merge them into a superset. Drag to reorder; drop an exercise between two of a superset to add it there, or away from it to take it out.")
        }
    }

    private var bottomPanel: some View {
        VStack(spacing: 8) {
            if editMode.isEditing {
                HStack {
                    Button("Cancel") { setSelecting(false) }
                    Spacer()
                    Button("Merge into Superset") { merge() }
                        .fontWeight(.semibold)
                        .disabled(selection.isEmpty)
                }
                .frame(minHeight: 44)
            } else {
                HStack(spacing: 12) {
                    Button { picker = .add } label: {
                        Label("Add Exercises", systemImage: "plus")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(.borderedProminent)
                    Button { setSelecting(true) } label: {
                        Text("Select").frame(minHeight: 34)
                    }
                    .buttonStyle(.bordered)
                    .disabled(draft.items.isEmpty)
                }
            }
            if !draft.items.isEmpty {
                Text(isRecord ? TemplateFormat.recordSummary(draft, unit: settings.weightUnit) : TemplateFormat.summary(draft))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    @ViewBuilder
    private func setSheet(_ editing: SetEditing) -> some View {
        if let item = draft.exercises.first(where: { $0.id == editing.exerciseID }),
           item.sets.indices.contains(editing.index) {
            let exercise = lookup[item.exerciseID]
            SetSheet(number: editing.index + 1, set: item.sets[editing.index], measure: measure(of: item),
                     weighted: exercise?.weighted ?? true,
                     lastWeightKnown: lastWeightKnown(item), isDone: isRecord,
                     // A template's value is for both sides; a record can keep what each side did (D23).
                     bothSides: isRecord && (item.sets[editing.index].bothSides || exercise?.bySide == true),
                     unit: settings.weightUnit,
                     canDelete: item.sets.count > 1) { result in
                draft.updateExercise(item.id) { exercise in
                    guard exercise.sets.indices.contains(editing.index) else { return }
                    if let result { exercise.sets[editing.index] = result } else { exercise.sets.remove(at: editing.index) }
                }
            }
        }
    }

    // MARK: Editing

    /// A record's empty weight is no weight; a template's is last time's (D4).
    private func lastWeightKnown(_ item: TemplateExercise) -> Bool {
        !isRecord && weightHistory.contains(item.exerciseID)
    }

    private func measure(of item: TemplateExercise) -> Measure {
        lookup[item.exerciseID]?.measure ?? (item.sets.first?.seconds != nil ? .time : .reps)
    }

    private func apply(_ target: PickerTarget, picked: [Exercise]) {
        switch target {
        case .add:
            draft.items.append(contentsOf: newExercises(picked).map(TemplateItem.exercise))
        case .addToSuperset(let id):
            draft.appendExercises(newExercises(picked), toSuperset: id)
        case .replace(let id):
            guard let exercise = picked.first else { return }
            draft.replaceExercise(id, with: exercise.id, measure: exercise.measure)
            if !exercise.weighted {
                draft.updateExercise(id) { item in
                    for index in item.sets.indices { item.sets[index].weightKg = nil }
                }
            }
        }
    }

    private func newExercises(_ picked: [Exercise]) -> [TemplateExercise] {
        picked.map { .new(exerciseID: $0.id, measure: $0.measure, restSeconds: settings.defaultRestSeconds) }
    }

    private func restSeconds(_ kind: RestEditing.Kind) -> Int {
        switch kind {
        case .exercise(let id): draft.exercises.first { $0.id == id }?.restSeconds ?? 0
        case .within(let id), .after(let id):
            draft.items.lazy.compactMap { item -> Int? in
                guard case .superset(let superset) = item, superset.id == id else { return nil }
                if case .within = kind { return superset.restWithinSeconds }
                return superset.restAfterSeconds
            }.first ?? 0
        }
    }

    private func setRest(_ kind: RestEditing.Kind, seconds: Int) {
        switch kind {
        case .exercise(let id): draft.updateExercise(id) { $0.restSeconds = seconds }
        case .within(let id): draft.updateSuperset(id) { $0.restWithinSeconds = seconds }
        case .after(let id): draft.updateSuperset(id) { $0.restAfterSeconds = seconds }
        }
    }

    private func setSelecting(_ selecting: Bool) {
        withAnimation {
            editMode = selecting ? .active : .inactive
            selection = []
        }
    }

    private func merge() {
        do {
            // 30 s between exercises as in the examples (SPEC D18); the usual rest after a round.
            try draft.mergeIntoSuperset(exerciseIDs: selection, restWithinSeconds: 30,
                                        restAfterSeconds: settings.defaultRestSeconds)
            setSelecting(false)
        } catch {
            mergeError = error
        }
    }

    private var mergeErrorMessage: String {
        switch mergeError {
        case .notContiguous: String(localized: "Select at least two neighbouring exercises.")
        case .alreadySuperset: String(localized: "These exercises already form a superset.")
        case nil: ""
        }
    }

    private func save() {
        if let record { return saveRecord(record) }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName: String
        if trimmed.isEmpty {
            let others = ((try? context.fetch(FetchDescriptor<Template>())) ?? []).filter { $0 !== template }.map(\.name)
            finalName = TemplateNaming.unique(String(localized: "New Workout"), among: others)
        } else {
            finalName = trimmed
        }
        if let template {
            template.name = finalName
            if template.definition != draft { template.definition = draft }
        } else {
            var last = FetchDescriptor<Template>(sortBy: [SortDescriptor(\.sortIndex, order: .reverse)])
            last.fetchLimit = 1
            let sortIndex = ((try? context.fetch(last))?.first?.sortIndex ?? -1) + 1
            let created = Template(name: finalName, definition: draft, sortIndex: sortIndex)
            context.insert(created)
            onCreate(created)
        }
        context.saveOrReport()
        dismiss()
    }

    /// Writes the record, or adds it to History (D16); records and "last done" follow.
    private func saveRecord(_ record: EditedRecord) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? (originalName.isEmpty ? String(localized: "Free Workout") : originalName) : trimmed
        record.save(context, EditedRecord.Edit(name: finalName, note: note, startedAt: startedAt,
                                               durationSeconds: durationSeconds, contents: draft, original: original,
                                               exerciseNotes: draft.exercises.map { exerciseNotes[$0.id] ?? "" }))
        dismiss()
    }
}

/// A History record in the editor (D16): what it starts from, and how the edit is written back.
/// TrainingLoop makes one from a `Workout` (RecordEditing.swift); Coach keeps no records.
struct EditedRecord {
    var name: String
    var definition: TemplateDefinition
    var startedAt: Date
    var durationSeconds: Int
    var note: String
    /// Exercise comments by the definition's exercise IDs (D7).
    var exerciseNotes: [UUID: String]
    let save: @MainActor (ModelContext, Edit) -> Void

    struct Edit {
        let name: String
        let note: String
        let startedAt: Date
        let durationSeconds: Int
        let contents: TemplateDefinition
        let original: TemplateDefinition
        /// In the order of `contents`' exercises.
        let exerciseNotes: [String]
    }
}

/// "1 · 8 reps · 60 kg"; an empty weight reads "last time's weight" in gray (DESIGN V6),
/// when there is one. A split set has a line for each side, L and R (D23).
struct SetLine: View {
    let number: Int
    let set: PlannedSet
    let weighted: Bool
    /// Whether the exercise has a recorded weight to fill an empty one in with.
    let lastWeightKnown: Bool
    let unit: WeightUnit

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(number.formatted())
                .foregroundStyle(.secondary)
                .frame(minWidth: 20, alignment: .leading)
            let sides = set.sides
            if set.isSplit {
                VStack(spacing: 4) {
                    line(sides[0], side: Text("L", comment: "Left side of a set"))
                    line(sides[1], side: Text("R", comment: "Right side of a set"))
                }
            } else {
                line(set, side: nil)
            }
        }
        .monospacedDigit()
    }

    private func line(_ set: PlannedSet, side: Text?) -> some View {
        HStack(spacing: 12) {
            if let side {
                side.font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
            }
            if let reps = set.reps, let seconds = set.seconds {
                Text(RepsInTimeText.text(TemplateFormat.reps(reps...reps), seconds: seconds))
            } else if let reps = set.reps {
                Text(TemplateFormat.reps(reps...reps))
            } else if let seconds = set.seconds {
                Text(TemplateFormat.duration(seconds))
            }
            Spacer()
            if weighted {
                if let weight = set.weightKg {
                    Text(unit.weightText(weight))
                } else if lastWeightKnown {
                    Text("last time's weight", comment: "Empty planned weight; the previous time's weight is used")
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
    }
}

private enum PickerTarget: Identifiable {
    case add
    case addToSuperset(UUID)
    /// A template exercise's ID.
    case replace(UUID)

    var id: String {
        switch self {
        case .add: "add"
        case .addToSuperset(let id): "superset-\(id)"
        case .replace(let id): id.uuidString
        }
    }

    var mode: ExercisePickerView.Mode {
        if case .replace = self { .replace } else { .add }
    }
}

private enum TextFocus: Hashable {
    case name, note
    case comment(UUID)
}

private struct SetEditing: Identifiable {
    let id = UUID()
    /// A template exercise's ID.
    let exerciseID: UUID
    let index: Int
}

private struct RestEditing: Identifiable {
    enum Kind {
        case exercise(UUID)
        case within(UUID)
        case after(UUID)
    }

    let id = UUID()
    let kind: Kind

    var title: String {
        switch kind {
        case .exercise: String(localized: "Rest")
        case .within: String(localized: "Rest Within Round")
        case .after: String(localized: "Rest After Round")
        }
    }
}
