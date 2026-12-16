import SwiftData

/// Coach's stored models. `Exercise` and `Template` are TrainingLoop's own files, compiled into Coach too
/// (PLAN, decision 30). Clients and sessions join in later steps as additive changes.
enum CoachSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [Exercise.self, Template.self]
    }
}

enum CoachMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [CoachSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
