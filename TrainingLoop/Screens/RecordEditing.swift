import Foundation
import SwiftData
import TrainingLoopCore

/// The template editor on a History record (SPEC D16): TrainingLoop only, Coach keeps no workouts.
extension TemplateEditorView {
    /// nil adds a finished workout to History.
    init(record workout: Workout?) {
        self.init(record: EditedRecord(workout))
    }
}

@MainActor
extension EditedRecord {
    init(_ workout: Workout?) {
        let definition = workout?.definition ?? TemplateDefinition()
        var notes: [UUID: String] = [:]
        if let workout {
            // `definition` lists the exercises in the entries' order.
            for (exercise, entry) in zip(definition.exercises, workout.orderedEntries) where !entry.note.isEmpty {
                notes[exercise.id] = entry.note
            }
        }
        // A workout added by hand: an hour that ended at the last full minute.
        let minute = Date(timeIntervalSinceReferenceDate: (Date.now.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
        self.init(name: workout?.name ?? "", definition: definition,
                  startedAt: workout?.startedAt ?? minute.addingTimeInterval(-3600),
                  durationSeconds: workout?.durationSeconds ?? 3600, note: workout?.note ?? "",
                  exerciseNotes: notes) { context, edit in
            context.saveRecord(workout, name: edit.name, note: edit.note, startedAt: edit.startedAt,
                               durationSeconds: edit.durationSeconds, contents: edit.contents, original: edit.original,
                               exerciseNotes: edit.exerciseNotes)
        }
    }
}
