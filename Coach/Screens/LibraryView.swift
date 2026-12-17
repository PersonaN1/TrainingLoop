import SwiftData
import SwiftUI
import TrainingLoopCore

/// The Library tab (DESIGN V5): the coach's templates, not yet any client's, and the exercise catalog
/// with the coach's own exercises. "+" adds to the section showing.
struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @State private var mode = Mode.templates
    @State private var editor: TemplateEditorTarget?
    @State private var exerciseEditor: ExerciseDraft?
    @State private var templateLimitReached = false
    @State private var exerciseLimitReached = false

    enum Mode: Hashable { case templates, exercises }

    var body: some View {
        NavigationStack {
            Group {
                switch mode {
                case .templates: LibraryTemplateList(modePicker: modePicker) { editor = .new }
                case .exercises: LibraryExerciseList(modePicker: modePicker) { exerciseEditor = $0 }
                }
            }
            .navigationTitle("Library")
            .navigationDestination(for: Template.self) { TemplateScreen(template: $0) }
            .navigationDestination(for: Exercise.self) { LibraryExerciseView(exercise: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    switch mode {
                    case .templates: Button("New Template", systemImage: "plus") { addTemplate() }
                    case .exercises: Button("New Exercise", systemImage: "plus") { addExercise() }
                    }
                }
            }
            .sheet(item: $editor) { TemplateEditorView(template: $0.template) }
            .sheet(item: $exerciseEditor) { ExerciseEditorView(draft: $0) }
            .templateLimitAlert(isPresented: $templateLimitReached)
            .exerciseLimitAlert(isPresented: $exerciseLimitReached)
        }
    }

    /// Under the large title, scrolling with the list, as History's in TrainingLoop (DESIGN V5).
    private var modePicker: some View {
        Picker("Section", selection: $mode) {
            Text("Templates").tag(Mode.templates)
            Text("Exercises").tag(Mode.exercises)
        }
        .pickerStyle(.segmented)
        .textCase(nil)
        .padding(.horizontal, -16)
    }

    private func addTemplate() {
        if context.hasRoom(in: .library) { editor = .new } else { templateLimitReached = true }
    }

    private func addExercise() {
        if context.customExerciseCount() >= Limits.maxCustomExercises {
            exerciseLimitReached = true
        } else {
            exerciseEditor = ExerciseDraft(primaryGroup: .fullBody, equipment: .bodyweight)
        }
    }
}

/// Template cards (DESIGN V5): a card as on a client's screen, "6 exercises · ~45 min" under it.
/// Who got a copy isn't shown: copies are independent (PLAN, decision 34).
private struct LibraryTemplateList<Picker: View>: View {
    @Environment(\.modelContext) private var context
    /// Two devices can give templates the same index; the older one goes first (TrainingLoop TECH T13).
    @Query(sort: [SortDescriptor(\Template.sortIndex), SortDescriptor(\Template.createdAt)])
    private var allTemplates: [Template]
    @Query private var links: [ClientTemplate]
    @Query private var allExercises: [Exercise]
    let modePicker: Picker
    let add: () -> Void
    @State private var pendingDelete: PersistentIdentifier?
    @State private var limitReached = false

    var body: some View {
        let lookup = ExerciseLookup(allExercises)
        let templates = TemplatePlaces(links: links).templates(allTemplates, in: .library)
        List {
            Section {
            } header: {
                modePicker
            }
            ForEach(templates, id: \.persistentModelID) { template in
                NavigationLink(value: template) {
                    TemplateCard(template: template, lookup: lookup, footer: LibraryFormat.footer(template.definition))
                }
                .swipeActions {
                    // No destructive role: it would remove the row before the confirmation.
                    Button("Delete", systemImage: "trash") { pendingDelete = template.persistentModelID }
                        .tint(.red)
                    Button("Duplicate", systemImage: "plus.square.on.square") {
                        if !context.duplicateInPlace(template) { limitReached = true }
                    }
                    .tint(.gray)
                }
                .confirmationDialog(
                    "Delete this template?",
                    isPresented: Binding(
                        get: { pendingDelete == template.persistentModelID },
                        set: { if !$0 { pendingDelete = nil } }
                    ),
                    titleVisibility: .visible
                ) {
                    Button("Delete", role: .destructive) { context.deleteTemplate(template) }
                } message: {
                    Text("Clients' copies stay.")
                }
            }
        }
        .listRowSpacing(12)
        .overlay {
            // An overlay, not a row: in a row the title gets cut to one line.
            if templates.isEmpty {
                ContentUnavailableView {
                    Label("Build Your First Template", systemImage: "list.bullet.rectangle")
                } description: {
                    Text("A template from the Library can go to any client: they get their own copy.")
                } actions: {
                    Button("New Template", action: add)
                }
            }
        }
        .templateLimitAlert(isPresented: $limitReached)
    }
}

/// A template card (DESIGN V3, V5): the name, up to 4 exercises, a gray footer.
struct TemplateCard: View {
    let template: Template
    let lookup: ExerciseLookup
    let footer: String

    var body: some View {
        let definition = template.definition
        VStack(alignment: .leading, spacing: 10) {
            Text(template.name).font(.headline)
            TemplateCardExercises(definition: definition, lookup: lookup, maxRows: 4)
            Text(footer)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 4)
    }
}

enum LibraryFormat {
    /// "6 exercises · ~45 min" under a card.
    static func footer(_ definition: TemplateDefinition) -> String {
        var parts = [String(localized: "\(definition.exercises.count) exercises")]
        if let minutes = definition.estimatedMinutes { parts.append(String(localized: "~\(minutes) min")) }
        return parts.joined(separator: " · ")
    }
}

/// TrainingLoop's catalog (DESIGN V5, TrainingLoop V10): search, filter, muscle groups, the "custom" and
/// "L+R" badges; under a name only the equipment, as the coach records no workouts. A tap on the coach's
/// own exercise opens its form, on a built-in one its description.
private struct LibraryExerciseList<Picker: View>: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Exercise> { !$0.isHidden && !$0.isArchived })
    private var exercises: [Exercise]
    let modePicker: Picker
    let edit: (ExerciseDraft) -> Void
    @State private var searchText = ""
    @State private var filter = ExerciseFilter()
    @State private var pendingDelete: Exercise?

    var body: some View {
        let sections = CatalogSection.make(exercises, filter: filter, search: searchText)
        List {
            Section {
            } header: {
                modePicker
            }
            if filter.isActive {
                ExerciseFilterChips(filter: $filter)
            }
            ForEach(sections, id: \.group) { section in
                Section(section.group.title) {
                    ForEach(section.exercises) { exercise in
                        if exercise.isCustom {
                            Button { edit(ExerciseDraft(editing: exercise)) } label: { row(exercise) }
                                .tint(.primary)
                                .swipeActions {
                                    Button("Delete", systemImage: "trash") { pendingDelete = exercise }
                                        .tint(.red)
                                }
                        } else {
                            NavigationLink(value: exercise) { row(exercise) }
                        }
                    }
                }
            }
        }
        .overlay { CatalogEmptyState(isEmpty: sections.isEmpty, search: searchText, filter: $filter) }
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { ExerciseFilterMenu(filter: $filter) }
        }
        .confirmationDialog("Delete this exercise?", isPresented: isDeleting, titleVisibility: .visible,
                            presenting: pendingDelete) { exercise in
            Button("Delete", role: .destructive) { delete(exercise) }
        } message: { exercise in
            if context.isInTemplate(exercise) {
                Text("It's used in templates, so it moves to the archive. You can restore it in Settings.")
            }
        }
    }

    private func row(_ exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(exercise.name)
                if exercise.bySide { BothSidesBadge() }
                if exercise.isCustom { CustomBadge() }
            }
            Text(exercise.equipment.title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var isDeleting: Binding<Bool> {
        Binding { pendingDelete != nil } set: { if !$0 { pendingDelete = nil } }
    }

    /// One in a template goes to the archive: the template still names it (TrainingLoop SPEC D8).
    private func delete(_ exercise: Exercise) {
        if context.isInTemplate(exercise) { exercise.isArchived = true } else { context.delete(exercise) }
        context.saveOrReport()
    }
}
