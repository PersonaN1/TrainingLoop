import SwiftData
import SwiftUI
import TrainingLoopCore

/// A built-in exercise's description, read-only (DESIGN V5): no chart or records, the coach records no
/// workouts. It can be copied into the coach's own, or hidden from the catalog (TrainingLoop SPEC D8).
struct LibraryExerciseView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var allExercises: [Exercise]
    let exercise: Exercise
    @State private var editor: ExerciseDraft?
    @State private var limitReached = false
    /// Hiding waits until the screen is gone, as in TrainingLoop.
    @State private var pendingHide = false

    var body: some View {
        List {
            Section {
                LabeledContent("Muscle Group", value: exercise.primaryGroup.title)
                if !exercise.muscles.isEmpty {
                    LabeledContent("Target Muscles", value: exercise.muscles.titles)
                }
                LabeledContent("Equipment", value: exercise.equipment.title)
                LabeledContent("Exercise Type", value: exercise.measure.title)
                LabeledContent("With Weight", value: exercise.weighted ? String(localized: "Yes") : String(localized: "No"))
                if exercise.bySide {
                    LabeledContent("Left and Right", value: String(localized: "Yes"))
                }
            }
            if !exercise.note.isEmpty {
                Section("Note") {
                    Text(exercise.note)
                }
            }
            Section {
                Button("Duplicate as Custom", systemImage: "plus.square.on.square") { duplicate() }
                Button("Hide from Catalog", systemImage: "eye.slash") {
                    pendingHide = true
                    dismiss()
                }
            } footer: {
                Text("Hidden exercises can be shown again in Settings.")
            }
        }
        .navigationTitle(exercise.name)
        .sheet(item: $editor) { ExerciseEditorView(draft: $0) }
        .exerciseLimitAlert(isPresented: $limitReached)
        .onDisappear {
            guard pendingHide else { return }
            pendingHide = false
            exercise.isHidden = true
            context.saveOrReport()
        }
    }

    private func duplicate() {
        guard context.customExerciseCount() < Limits.maxCustomExercises else {
            limitReached = true
            return
        }
        let name = ExerciseName.copyName(of: exercise.name, otherNames: allExercises.flatMap(\.allNames))
        editor = ExerciseDraft(copying: exercise, name: name)
    }
}
