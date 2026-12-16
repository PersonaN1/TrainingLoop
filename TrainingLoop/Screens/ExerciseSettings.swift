import SwiftData
import SwiftUI

/// Settings → Exercises (SPEC D8, DESIGN V12): hidden built-in exercises and the archive of custom ones.
/// Coach shares this file (DESIGN V6).
struct ExerciseSettingsSection: View {
    @Query(filter: #Predicate<Exercise> { $0.isHidden && $0.builtinKey != nil })
    private var hidden: [Exercise]
    @Query(filter: #Predicate<Exercise> { $0.isArchived && $0.builtinKey == nil })
    private var archived: [Exercise]

    var body: some View {
        Section("Exercises") {
            NavigationLink {
                HiddenExercisesView()
            } label: {
                LabeledContent("Hidden Exercises", value: hidden.count.formatted())
            }
            NavigationLink {
                ArchivedExercisesView()
            } label: {
                LabeledContent("Archive", value: archived.count.formatted())
            }
        }
    }
}

/// Built-in exercises hidden from the catalog (SPEC D8); unhiding returns them.
private struct HiddenExercisesView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Exercise> { $0.isHidden && $0.builtinKey != nil })
    private var exercises: [Exercise]

    var body: some View {
        ExerciseRestoreList(exercises: exercises, emptyText: "No hidden exercises", actionTitle: "Show") { exercise in
            exercise.isHidden = false
            context.saveOrReport()
        }
        .navigationTitle("Hidden Exercises")
    }
}

/// Custom exercises deleted after they reached the history (SPEC D8); restoring returns them to the catalog.
private struct ArchivedExercisesView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Exercise> { $0.isArchived && $0.builtinKey == nil })
    private var exercises: [Exercise]

    var body: some View {
        ExerciseRestoreList(exercises: exercises, emptyText: "The archive is empty", actionTitle: "Restore") { exercise in
            exercise.isArchived = false
            context.saveOrReport()
        }
        .navigationTitle("Archive")
    }
}

private struct ExerciseRestoreList: View {
    let exercises: [Exercise]
    let emptyText: LocalizedStringKey
    let actionTitle: LocalizedStringKey
    let restore: (Exercise) -> Void

    var body: some View {
        let sorted = exercises.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        List(sorted) { exercise in
            HStack {
                Text(exercise.name)
                Spacer()
                Button(actionTitle) { restore(exercise) }
                    .buttonStyle(.borderless)
            }
        }
        .overlay {
            if exercises.isEmpty {
                ContentUnavailableView(emptyText, systemImage: "tray")
            }
        }
    }
}
