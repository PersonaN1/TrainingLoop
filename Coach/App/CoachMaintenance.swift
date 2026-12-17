import SwiftData

/// Cleanup after iCloud brings in rows from the coach's other devices (TECH T13, as TrainingLoop's
/// `SyncMaintenance`). Each device adds the built-in exercises on its first launch, so the catalog arrives twice:
/// the copies merge into one. Templates and Sessions refer to exercises by `id`, which the copies share.
/// Custom exercises two devices named alike get "Name (2)". Runs at launch, when the app becomes active and
/// after imports.
@MainActor
enum CoachMaintenance {
    static func run(_ context: ModelContext) {
        ExerciseCopies.merge(context)
        ExerciseCopies.renameClashingCustoms(context)
        if context.hasChanges { context.saveOrReport() }
    }
}
