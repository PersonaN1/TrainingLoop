import Foundation
import SwiftData
import Testing
@testable import Coach
import TrainingLoopCore

/// The Library (PLAN, decision 34; DESIGN V5): the catalog, templates, their copies.
@MainActor
struct LibraryTests {
    /// Kept by the test: a context outlives its container only as a crash.
    private let container: ModelContainer

    init() throws {
        container = try ModelContainer(for: Schema(versionedSchema: CoachSchemaV1.self),
                                       migrationPlan: CoachMigrationPlan.self,
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    private func makeContext() throws -> ModelContext { container.mainContext }

    @Test func catalogHasTheBuiltInExercises() throws {
        let context = try makeContext()
        BuiltinSeeder.addMissing(context)
        BuiltinSeeder.addMissing(context)

        #expect(try context.fetchCount(FetchDescriptor<Exercise>()) == BuiltinExercises.all.count)
    }

    /// The coach records no workouts: no exercise has history, so its type can always change.
    @Test func noExerciseHasHistory() throws {
        let context = try makeContext()
        BuiltinSeeder.addMissing(context)
        let exercises = try context.fetch(FetchDescriptor<Exercise>())

        #expect(!exercises.contains { context.hasHistory($0) })
        #expect(context.exerciseIDsWithWeightHistory(among: exercises.map(\.id)).isEmpty)
    }

    @Test func duplicateIsAnIndependentCopyRightAfter() throws {
        let context = try makeContext()
        let exerciseID = BuiltinExercises.all[0].exerciseID
        let definition = TemplateDefinition(items: [.exercise(.new(exerciseID: exerciseID, measure: .reps, restSeconds: 90))])
        let beginner = Template(name: "Beginner", definition: definition, sortIndex: 0)
        context.insert(beginner)
        context.insert(Template(name: "Advanced", definition: TemplateDefinition(), sortIndex: 1))
        context.saveOrReport()

        #expect(context.duplicate(beginner))
        let templates = try context.fetch(FetchDescriptor<Template>(sortBy: [SortDescriptor(\.sortIndex)]))
        #expect(templates.map(\.name) == ["Beginner", "Beginner (2)", "Advanced"])
        #expect(templates[1].definition == definition)
        #expect(templates[1].id != beginner.id)
    }

    @Test func cardFooterHasExercisesAndMinutes() {
        let ids = BuiltinExercises.all.prefix(2).map(\.exerciseID)
        let definition = TemplateDefinition(items: ids.map { .exercise(.new(exerciseID: $0, measure: .reps, restSeconds: 90)) })
        let footer = LibraryFormat.footer(definition)

        #expect(footer.hasPrefix(String(localized: "\(2) exercises")))
        #expect(footer.contains("~"))
    }
}
