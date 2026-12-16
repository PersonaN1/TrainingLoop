import SwiftData

/// Coach's stored models. `Exercise` and `Template` are TrainingLoop's own files, compiled into Coach too
/// (PLAN, decision 30). Additive changes (a new model, a new optional or defaulted field) migrate on their own,
/// as in TrainingLoop's `SchemaV1`; sessions join in step 5.
enum CoachSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [Exercise.self, Template.self, Client.self, ClientTemplate.self]
    }
}

enum CoachMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [CoachSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
