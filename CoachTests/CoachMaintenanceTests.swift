import Foundation
import SwiftData
import Testing
import TrainingLoopCore
@testable import Coach

/// The built-in catalog each of the coach's devices adds before iCloud sync merges into one (TECH T13).
@MainActor
struct CoachMaintenanceTests {
    /// Held for the test's life: `mainContext` doesn't keep its container.
    let container: ModelContainer

    init() throws {
        container = try ModelContainer(
            for: Schema(versionedSchema: CoachSchemaV1.self),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    private var context: ModelContext { container.mainContext }

    private var exercises: [Exercise] {
        (try? context.fetch(FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
    }

    /// The whole catalog, as a device adds it on its first launch, on day N.
    private func seedCatalog(on day: Int) {
        for builtin in BuiltinExercises.all {
            let exercise = Exercise(builtin: builtin)
            exercise.createdAt = Date(timeIntervalSince1970: TimeInterval(day) * 86_400)
            context.insert(exercise)
        }
        context.saveOrReport()
    }

    @Test func twoDevicesCatalogsMergeIntoOne() throws {
        seedCatalog(on: 1)
        seedCatalog(on: 2)
        let key = try #require(BuiltinExercises.all.first?.key)
        let edited = try #require(exercises.last { $0.builtinKey == key })
        edited.note = "Seat 4"
        edited.isHidden = true
        context.saveOrReport()

        CoachMaintenance.run(context)

        #expect(exercises.count == BuiltinExercises.all.count)
        #expect(Set(exercises.map(\.id)).count == exercises.count)
        let kept = try #require(exercises.first { $0.builtinKey == key })
        #expect(kept.createdAt == Date(timeIntervalSince1970: 86_400))
        #expect(kept.note == "Seat 4")
        #expect(kept.isHidden)
    }

    @Test func customsNamedAlikeOnTwoDevicesGetASuffix() {
        for day in [1, 2] {
            let custom = Exercise(name: "Sled Push", measure: .reps, weighted: true, primaryGroup: .legs, equipment: .machine)
            custom.createdAt = Date(timeIntervalSince1970: TimeInterval(day) * 86_400)
            context.insert(custom)
        }
        context.saveOrReport()

        CoachMaintenance.run(context)

        #expect(exercises.filter { $0.builtinKey == nil }.map(\.name) == ["Sled Push", "Sled Push (2)"])
    }

    @Test func nothingToMergeChangesNothing() {
        seedCatalog(on: 1)

        CoachMaintenance.run(context)

        #expect(exercises.count == BuiltinExercises.all.count)
        #expect(!context.hasChanges)
    }
}
