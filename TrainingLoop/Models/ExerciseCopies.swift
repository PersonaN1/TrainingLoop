import Foundation
import SwiftData
import TrainingLoopCore

/// The exercise part of merging copies that two devices made (TECH T13), shared by TrainingLoop
/// (`Deduplication`) and Coach (`CoachMaintenance`): each device adds the built-in exercises on its first
/// launch, before iCloud brings the other device's rows, and CloudKit allows no unique constraints.
/// The copy kept is chosen by synced values only, so two devices merging at once end with the same row.
enum ExerciseCopies {
    // MARK: Exercises

    /// Rows with one `id`: the built-in exercise each device created. The oldest stays and takes
    /// what the user changed on the others: note, target muscles, sides, hidden, archived.
    @MainActor
    static func merge(_ context: ModelContext) {
        let exercises: [Exercise]
        do {
            exercises = try context.fetch(FetchDescriptor<Exercise>())
        } catch {
            Persistence.report("Fetching exercises for merging failed", error)
            return
        }
        for copies in Dictionary(grouping: exercises, by: \.id).values where copies.count > 1 {
            let sorted = copies.sorted(by: isKeptFirst)
            let kept = sorted[0]
            for copy in sorted.dropFirst() {
                merge(copy, into: kept)
                context.delete(copy)
            }
        }
    }

    private static func isKeptFirst(_ a: Exercise, _ b: Exercise) -> Bool {
        if a.createdAt != b.createdAt { return a.createdAt < b.createdAt }
        return (a.note, a.musclesRaw.joined(separator: ",")) < (b.note, b.musclesRaw.joined(separator: ","))
    }

    /// A value the user changed beats the catalog's; two different notes are both kept.
    private static func merge(_ copy: Exercise, into kept: Exercise) {
        if kept.note.isEmpty {
            kept.note = copy.note
        } else if !copy.note.isEmpty, copy.note != kept.note {
            kept.note = (kept.note + "\n" + copy.note).cappedNote
        }
        kept.isHidden = kept.isHidden || copy.isHidden
        kept.isArchived = kept.isArchived || copy.isArchived
        guard let builtin = kept.builtin else { return }
        let catalogMuscles = Muscle.ordered(builtin.muscles, primary: builtin.primaryGroup).map(\.rawValue)
        if kept.musclesRaw == catalogMuscles, copy.musclesRaw != catalogMuscles { kept.musclesRaw = copy.musclesRaw }
        if kept.bySide == builtin.bySide, copy.bySide != builtin.bySide { kept.bySide = copy.bySide }
    }

    // MARK: Custom names

    /// Custom exercises that two devices named alike (SPEC D8: names are unique): the newer one
    /// becomes "Name (2)".
    @MainActor
    static func renameClashingCustoms(_ context: ModelContext) {
        let customs = (try? context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.builtinKey == nil }))) ?? []
        guard customs.count > 1 else { return }
        let sorted = customs.sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
        var taken: [String] = []
        for custom in sorted {
            if ExerciseName.problem(custom.name, otherNames: taken) == .duplicate {
                custom.customName = ExerciseName.copyName(of: custom.name, otherNames: customs.map(\.name))
            }
            taken.append(custom.name)
        }
    }
}
