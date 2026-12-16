import Foundation
import SwiftData
import Testing
@testable import Coach
import TrainingLoopCore

/// Coach's store opens with TrainingLoop's shared models (PLAN, decision 30).
@MainActor
struct CoachStoreTests {
    @Test func storesSharedModels() throws {
        let container = try ModelContainer(for: Schema(versionedSchema: CoachSchemaV1.self),
                                           migrationPlan: CoachMigrationPlan.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let exercise = Exercise(name: "Squat", measure: .reps, weighted: true, primaryGroup: .legs, equipment: .barbell)
        context.insert(exercise)
        context.insert(Template(name: "Legs", definition: TemplateDefinition(), sortIndex: 0))
        context.saveOrReport()

        #expect(try context.fetchCount(FetchDescriptor<Exercise>()) == 1)
        #expect(try context.fetch(FetchDescriptor<Template>()).map(\.name) == ["Legs"])
    }

}
