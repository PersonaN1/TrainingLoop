import SwiftData

/// The stored models. Additive changes (a new model, a new optional or defaulted field — e.g. `Session` and
/// `Workout.sessionID` in 1.3) migrate on their own; a change that needs a mapping gets a new schema
/// version and a migration stage.
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [Exercise.self, Template.self, Workout.self, WorkoutEntry.self, WorkoutSet.self, Session.self]
    }
}

enum TrainingLoopMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
