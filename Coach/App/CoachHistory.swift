import Foundation
import SwiftData

/// TrainingLoop's history questions, answered for Coach: the coach records no workouts, so no exercise
/// has history. Shared screens ask these; TrainingLoop answers from its workouts (Workout.swift).
extension ModelContext {
    func hasHistory(_ exercise: Exercise) -> Bool { false }

    func exerciseIDsWithWeightHistory(among ids: some Sequence<UUID>) -> Set<UUID> { [] }
}
