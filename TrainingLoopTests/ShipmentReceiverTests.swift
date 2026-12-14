import Foundation
import SwiftData
import Testing
@testable import TrainingLoop
import TrainingLoopCore

/// A coach's shipment taken into the store (SPEC D29), on the shared test links of TrainingLoopCore.
@MainActor
struct ShipmentReceiverTests {
    let store: TestStore
    var context: ModelContext { store.context }
    static let legsID = UUID(uuidString: "00010203-0405-0607-0809-0A0B0C0D0E0F")!

    init() throws {
        store = try TestStore()
        BuiltinSeeder.addMissing(store.context)
    }

    struct Fixture: Decodable {
        let name: String
        let payload: String
    }

    /// The simulator reads the repository's file: Swift, the web page and these tests share one set of links.
    static func fixture(_ name: String) throws -> Shipment {
        let url = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Packages/TrainingLoopCore/Tests/TrainingLoopCoreTests/Fixtures/shipments-v1.json")
        let fixtures = try JSONDecoder().decode([Fixture].self, from: Data(contentsOf: url))
        let payload = try #require(fixtures.first { $0.name == name }).payload
        return try ShipmentCodec.shipment(fromPayload: payload)
    }

    func accept(_ shipment: Shipment, choices: [UUID: ShipmentImport.Choice] = [:]) -> ShipmentImport.Plan {
        let plan = ShipmentReceiver.plan(shipment, context: context)
        ShipmentReceiver.accept(plan, choices: choices, context: context)
        return plan
    }

    var templates: [Template] { (try? context.fetch(FetchDescriptor<Template>(sortBy: [SortDescriptor(\.sortIndex)]))) ?? [] }
    var sessions: [Session] { (try? context.fetch(FetchDescriptor<Session>(sortBy: [SortDescriptor(\.dayKey)]))) ?? [] }

    @Test func fullLinkLandsInTheStore() throws {
        let shipment = try Self.fixture("full")
        accept(shipment)

        let legs = try #require(templates.first { $0.id == Self.legsID })
        #expect(legs.name == "Ноги + кор")
        #expect(legs.coachName == "Алексей Тренер")
        #expect(legs.received?.sentName == "Ноги + кор")
        #expect(legs.definition.exercises.count == 4)
        #expect(templates.count == 2)

        let lunge = try #require(try context.fetch(FetchDescriptor<Exercise>()).first { $0.customName == "Выпады назад с гирей" })
        #expect(lunge.bySide && lunge.weighted && lunge.equipment == .kettlebell)
        #expect(lunge.muscles.contains(.glutes))
        #expect(legs.definition.exerciseIDs.contains(lunge.id))

        #expect(sessions.count == 2)
        #expect(sessions[0].id == shipment.sessions[0].id)
        #expect(sessions[0].templateID == Self.legsID)
        #expect(sessions[0].coachName == "Алексей Тренер")
        #expect(sessions[1].name == "Бег 5 км")

        #expect(ShipmentReceiver.plan(shipment, context: context).isAlreadyTaken)
    }

    @Test func coachIDIsStored() throws {
        let shipment = try Self.fixture("coach ID")
        accept(shipment)
        #expect(templates.first?.coachID == shipment.coachID)
        #expect(shipment.coachID != nil)
    }

    @Test func doneSessionIsNotTouched() throws {
        let shipment = try Self.fixture("full")
        accept(shipment)
        let run = sessions[1]
        let workout = Workout(name: "Бег", startedAt: TestStore.date(1))
        workout.isActive = false
        workout.sessionID = run.id
        context.insert(workout)
        run.edit { $0.dayKey = 20261211 }
        sessions[0].edit { $0.dayKey = 20261209 }
        context.saveOrReport()

        let plan = accept(shipment)
        #expect(plan.sessions.map(\.action) == [.update, .keepDone])
        #expect(sessions.map(\.dayKey) == [20261208, 20261211])
    }

    @Test func keepMineKeepsTheEditAndAddsTheCoachs() throws {
        var shipment = try Self.fixture("full")
        accept(shipment)
        let legs = try #require(templates.first { $0.id == Self.legsID })
        legs.name = "Мои ноги"
        context.saveOrReport()

        shipment.templates[0].items.removeLast()
        let plan = accept(shipment, choices: [Self.legsID: .keepMine])
        #expect(plan.templates[0].status == .editedByTrainee)
        #expect(templates.count == 3)
        let mine = try #require(templates.first { $0.name == "Мои ноги" })
        #expect(mine.id != Self.legsID && mine.coachName == nil && mine.receivedData == nil)
        #expect(mine.definition.exercises.count == 4)
        let coachs = try #require(templates.first { $0.id == Self.legsID })
        #expect(coachs.name == "Ноги + кор" && coachs.definition.exercises.count == 2)
        #expect(sessions[0].templateID == Self.legsID)
    }

    @Test func archivedAndHiddenExercisesComeBack() throws {
        let squat = try #require(try context.fetch(FetchDescriptor<Exercise>()).first { $0.builtinKey == "barbell_back_squat" })
        squat.isHidden = true
        let rings = Exercise(name: "Отжимания на кольцах", measure: .repsAndTime, weighted: false, primaryGroup: .chest,
                             equipment: .other)
        rings.isArchived = true
        context.insert(rings)
        context.saveOrReport()

        accept(try Self.fixture("full"))
        #expect(!squat.isHidden)
        #expect(!rings.isArchived)
        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        #expect(exercises.filter { $0.customName?.hasPrefix("Отжимания на кольцах") == true }.count == 1)
    }

    /// The same shipment accepted on two devices meets after sync: one template, one session.
    @Test func copiesFromTwoDevicesMerge() throws {
        let shipment = try Self.fixture("full")
        accept(shipment)
        // As if iCloud brought the other device's rows: planned without this device's templates and sessions.
        let otherDevice = ShipmentImport.plan(shipment, store: ShipmentImport.Store(
            exercises: ShipmentReceiver.store(context).exercises))
        #expect(otherDevice.templates.allSatisfy { $0.status == .new })
        ShipmentReceiver.accept(otherDevice, context: context)
        #expect(templates.count == 4 && sessions.count == 4)
        Deduplication.run(context)
        #expect(templates.count == 2 && sessions.count == 2)
    }
}
