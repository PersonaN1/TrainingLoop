import Foundation
import Testing
@testable import TrainingLoopCore

/// Taking a shipment in (SPEC D29), on the shared test links: `applied` plays the app's part, so a second shipment
/// is planned against what the first one left.
struct ShipmentImportTests {
    typealias Import = ShipmentImport

    static func fixture(_ name: String) throws -> Shipment {
        let fixture = try #require(ShipmentCodecTests.fixtures.first { $0.name == name })
        return try ShipmentCodec.shipment(fromPayload: fixture.payload)
    }

    static let squat = BuiltinExercises.exercise(number: 1)!
    static let legsID = UUID(uuidString: "00010203-0405-0607-0809-0A0B0C0D0E0F")!

    /// The built-in exercises as the app seeds them.
    static func seeded() -> Import.Store {
        Import.Store(exercises: BuiltinExercises.all.map(stored))
    }

    static func stored(_ builtin: BuiltinExercise) -> Import.StoredExercise {
        Import.StoredExercise(id: builtin.exerciseID, builtinKey: builtin.key,
                              names: ["en", "ru"].map { builtin.name(languageCode: $0) },
                              measure: builtin.measure, weighted: builtin.weighted, bySide: builtin.bySide)
    }

    /// What the app does with the operations.
    static func applied(_ operations: [Import.Operation], to store: Import.Store, coach: String = "Алексей Тренер",
                        coachID: UUID? = nil) -> Import.Store {
        var store = store
        for operation in operations {
            switch operation {
            case .createBuiltinExercise(let builtin):
                store.exercises.append(stored(builtin))
            case .createExercise(let id, let custom):
                store.exercises.append(.init(id: id, names: [custom.name], measure: custom.measure,
                                             weighted: custom.weighted, bySide: custom.bySide))
            case .showExercise(let id):
                if let i = store.exercises.firstIndex(where: { $0.id == id }) { store.exercises[i].isHidden = false }
            case .restoreExercise(let id):
                if let i = store.exercises.firstIndex(where: { $0.id == id }) { store.exercises[i].isArchived = false }
            case .detachTemplate(let id, let newID):
                if let i = store.templates.firstIndex(where: { $0.id == id }) {
                    store.templates[i].id = newID
                    store.templates[i].received = nil
                }
            case .createTemplate(let id, let name, let definition, let received):
                store.templates.append(.init(id: id, name: name, definition: definition, received: received))
            case .replaceTemplate(let id, let name, let definition, let received):
                if let i = store.templates.firstIndex(where: { $0.id == id }) {
                    store.templates[i] = .init(id: id, name: name, definition: definition, received: received)
                }
            case .createSession(let s):
                store.sessions.append(.init(id: s.id, day: s.day, minuteOfDay: s.minuteOfDay, templateID: s.templateID,
                                            name: s.name, coachName: coach, coachID: coachID))
            case .updateSession(let s):
                if let i = store.sessions.firstIndex(where: { $0.id == s.id }) {
                    store.sessions[i] = .init(id: s.id, day: s.day, minuteOfDay: s.minuteOfDay, templateID: s.templateID,
                                              name: s.name, coachName: coach, coachID: coachID)
                }
            }
        }
        return store
    }

    static func taken(_ shipment: Shipment, into store: Import.Store) -> Import.Store {
        applied(Import.plan(shipment, store: store).operations(), to: store, coach: shipment.coachName,
                coachID: shipment.coachID)
    }

    // MARK: A first shipment

    @Test func fullShipmentIntoASeededStore() throws {
        let shipment = try Self.fixture("full")
        let plan = Import.plan(shipment, store: Self.seeded())
        #expect(plan.coachName == "Алексей Тренер")
        #expect(plan.comment == "Неделя 3: добавляем вес в приседе")
        #expect(plan.limitProblem == nil)

        // Both coach exercises are new; the built-in ones are found and not listed.
        #expect(plan.notableExercises.map(\.custom?.name) == ["Выпады назад с гирей", "Отжимания на кольцах"])
        #expect(plan.notableExercises.allSatisfy { $0.action == .create })
        #expect(plan.exercises.filter { $0.builtin != nil }.allSatisfy { $0.action == .use })

        #expect(plan.templates.map(\.status) == [.new, .new])
        #expect(plan.templates.map(\.name) == ["Ноги + кор", "Верх"])
        #expect(plan.templates[0].note == "Разминка 10 минут")
        #expect(plan.templates[0].exerciseNotes == ["пауза внизу 1 с"])

        let legs = plan.templates[0].definition
        #expect(legs.exercises.count == 4)
        #expect(legs.exercises[0].exerciseID == Self.squat.exerciseID)
        #expect(legs.exercises[0].restSeconds == 180)
        // The lunge is done by side: both sides and the split set stay.
        #expect(legs.exercises[1].sets[0].bothSides)
        #expect(legs.exercises[1].sets[1].right == PlannedSet.Side(reps: 8, weightKg: 16))
        // Reps in time keeps both values.
        #expect(legs.exercises[2].sets[0] == PlannedSet(reps: 20, seconds: 60))
        guard case .superset(let superset) = legs.items[2] else {
            Issue.record("The third item is a superset")
            return
        }
        #expect(superset.restWithinSeconds == 15 && superset.restAfterSeconds == 90)

        #expect(plan.sessions.map(\.action) == [.create, .create])
        #expect(plan.sessions[0].session.templateID == Self.legsID)
        #expect(plan.sessions[0].session.name == "Ноги + кор")
        #expect(plan.sessions[0].session.minuteOfDay == 19 * 60)
        #expect(plan.sessions[1].session.name == "Бег 5 км")
        #expect(!plan.isAlreadyTaken)

        let operations = plan.operations()
        #expect(operations.filter { if case .createExercise = $0 { true } else { false } }.count == 2)
        #expect(operations.filter { if case .createTemplate = $0 { true } else { false } }.count == 2)
        #expect(operations.filter { if case .createSession = $0 { true } else { false } }.count == 2)
    }

    @Test func theSameLinkTwiceChangesNothing() throws {
        let shipment = try Self.fixture("full")
        let store = Self.taken(shipment, into: Self.seeded())
        let again = Import.plan(shipment, store: store)
        #expect(again.isAlreadyTaken)
        #expect(again.operations().isEmpty)
        // The coach's exercises are found by name now.
        #expect(again.notableExercises.allSatisfy { $0.isMatchedByName && $0.action == .use })
    }

    @Test func coachIDIsKeptOnSessions() throws {
        let shipment = try Self.fixture("coach ID")
        #expect(shipment.coachID == UUID(uuidString: "40414243-4445-4647-4849-4A4B4C4D4E4F"))
        let plan = Import.plan(shipment, store: Self.seeded())
        #expect(plan.coachID == shipment.coachID)
        #expect(try Self.fixture("coach ID that doesn't read is skipped").coachID == nil)
    }

    // MARK: Exercises (decision 5)

    @Test func hiddenBuiltinIsShownAndMissingOneIsMade() throws {
        let shipment = try Self.fixture("minimal")
        var store = Self.seeded()
        store.exercises[0].isHidden = true
        #expect(Import.plan(shipment, store: store).exercises.map(\.action) == [.show])
        #expect(Import.plan(shipment, store: Import.Store()).exercises.map(\.action) == [.createBuiltin])
    }

    static func shipment(custom: Shipment.CustomExercise) -> Shipment {
        Shipment(coachName: "Тренер", customExercises: [custom], templates: [
            .init(id: UUID(), name: "Кольца", items: [.exercise(.init(ref: .custom(0), sets: [PlannedSet(reps: 10)],
                                                                    restSeconds: 60))]),
        ])
    }

    static let rings = Shipment.CustomExercise(name: "Отжимания на кольцах", measure: .reps, weighted: false,
                                               primaryGroup: .chest, equipment: .other)

    @Test func customExerciseIsFoundByNameWhenTheTypeAgrees() {
        let mine = Import.StoredExercise(id: UUID(), names: ["отжимания  на КОЛЬЦАХ"], measure: .reps, weighted: false)
        let step = Import.plan(Self.shipment(custom: Self.rings), store: Import.Store(exercises: [mine])).exercises[0]
        #expect(step.exerciseID == mine.id && step.action == .use && step.isMatchedByName)
    }

    @Test func archivedCustomExerciseComesBack() {
        let mine = Import.StoredExercise(id: UUID(), names: ["Отжимания на кольцах"], measure: .reps, weighted: false,
                                         isArchived: true)
        let plan = Import.plan(Self.shipment(custom: Self.rings), store: Import.Store(exercises: [mine]))
        #expect(plan.exercises[0].action == .restore)
        #expect(plan.operations().contains(.restoreExercise(mine.id)))
    }

    @Test func anotherTypeGetsASuffixAndIsFoundNextTime() {
        let mine = Import.StoredExercise(id: UUID(), names: ["Отжимания на кольцах"], measure: .reps, weighted: true)
        let shipment = Self.shipment(custom: Self.rings)
        let plan = Import.plan(shipment, store: Import.Store(exercises: [mine]))
        let step = plan.exercises[0]
        #expect(step.action == .create)
        #expect(step.custom?.name == "Отжимания на кольцах (2)")
        #expect(step.sentName == "Отжимания на кольцах")
        #expect(step.exerciseID != mine.id)

        let store = Self.applied(plan.operations(), to: Import.Store(exercises: [mine]))
        let again = Import.plan(shipment, store: store).exercises[0]
        #expect(again.action == .use && again.exerciseID == step.exerciseID)
    }

    @Test func customNamedLikeABuiltinTakesTheBuiltinWhenTheTypeAgrees() {
        let squat = Shipment.CustomExercise(name: Self.squat.name(languageCode: "ru"), measure: .reps, weighted: true,
                                            primaryGroup: .legs, equipment: .barbell)
        let step = Import.plan(Self.shipment(custom: squat), store: Self.seeded()).exercises[0]
        #expect(step.exerciseID == Self.squat.exerciseID && step.isMatchedByName && step.builtin == Self.squat)
    }

    @Test func setsKeepOnlyWhatTheFoundExerciseRecords() {
        // The trainee's exercise isn't done by side: a split set comes in as a plain one.
        let mine = Import.StoredExercise(id: UUID(), names: ["Отжимания на кольцах"], measure: .reps, weighted: false)
        let shipment = Shipment(coachName: "Т", customExercises: [Self.rings], templates: [
            .init(id: UUID(), name: "К", items: [.exercise(.init(ref: .custom(0), sets: [
                PlannedSet(reps: 10, seconds: 30, weightKg: 5, right: .init(reps: 8)),
            ], restSeconds: 60))]),
        ])
        let set = Import.plan(shipment, store: Import.Store(exercises: [mine])).templates[0].definition.exercises[0].sets[0]
        #expect(set == PlannedSet(reps: 10))
    }

    // MARK: Templates (decisions 7, 23)

    static func edited(_ store: Import.Store, _ change: (inout Import.StoredTemplate) -> Void) -> Import.Store {
        var store = store
        let i = store.templates.firstIndex { $0.id == legsID }!
        change(&store.templates[i])
        return store
    }

    static func coachChanged(_ shipment: Shipment) -> Shipment {
        var shipment = shipment
        guard case .exercise(var first) = shipment.templates[0].items[0] else { return shipment }
        first.sets.append(PlannedSet(reps: 3, weightKg: 110))
        shipment.templates[0].items[0] = .exercise(first)
        return shipment
    }

    @Test func coachChangedIsReplaced() throws {
        let first = try Self.fixture("full")
        let store = Self.taken(first, into: Self.seeded())
        let plan = Import.plan(Self.coachChanged(first), store: store)
        #expect(plan.templates.map(\.status) == [.changedByCoach, .unchanged])
        let after = Self.applied(plan.operations(), to: store)
        #expect(after.templates.first { $0.id == Self.legsID }?.definition.exercises[0].sets.count == 3)
        #expect(Import.plan(Self.coachChanged(first), store: after).isAlreadyTaken)
    }

    @Test func traineeEditAloneIsKept() throws {
        let first = try Self.fixture("full")
        let store = Self.edited(Self.taken(first, into: Self.seeded())) { $0.name = "Мои ноги" }
        let plan = Import.plan(first, store: store)
        #expect(plan.templates[0].status == .unchanged)
        #expect(plan.operations().isEmpty)
    }

    @Test func bothChangedReplacesByDefault() throws {
        let first = try Self.fixture("full")
        let store = Self.edited(Self.taken(first, into: Self.seeded())) { $0.name = "Мои ноги" }
        let plan = Import.plan(Self.coachChanged(first), store: store)
        let step = plan.templates[0]
        #expect(step.status == .editedByTrainee)
        #expect(step.storedName == "Мои ноги")
        let after = Self.applied(plan.operations(), to: store)
        let legs = after.templates.filter { $0.id == Self.legsID }
        #expect(legs.count == 1 && legs[0].name == "Ноги + кор")
        #expect(after.templates.count == 2)
    }

    @Test func keepMineAddsTheCoachsAsANewTemplate() throws {
        let first = try Self.fixture("full")
        let store = Self.edited(Self.taken(first, into: Self.seeded())) {
            $0.definition.items.removeLast()
        }
        let plan = Import.plan(Self.coachChanged(first), store: store)
        #expect(plan.templates[0].status == .editedByTrainee)
        let operations = plan.operations(choices: [Self.legsID: .keepMine])
        let after = Self.applied(operations, to: store)
        #expect(after.templates.count == 3)
        // The coach's version keeps the coach's ID, so the sessions and the next shipments follow it.
        let coachs = try #require(after.templates.first { $0.id == Self.legsID })
        #expect(coachs.name == "Ноги + кор 2")
        #expect(coachs.definition.exercises.count == 4)
        let mine = try #require(after.templates.first { $0.name == "Ноги + кор" })
        #expect(mine.id != Self.legsID && mine.received == nil && mine.definition.exercises.count == 2)
        #expect(Import.plan(Self.coachChanged(first), store: after).isAlreadyTaken)
    }

    @Test func deletedTemplateIsMadeAgain() throws {
        let first = try Self.fixture("full")
        var store = Self.taken(first, into: Self.seeded())
        store.templates.removeAll { $0.id == Self.legsID }
        #expect(Import.plan(first, store: store).templates.map(\.status) == [.new, .unchanged])
    }

    @Test func aNameTakenByTheTraineeGetsANumberAndStaysUnchangedNextTime() throws {
        let first = try Self.fixture("minimal")
        let own = Import.StoredTemplate(id: UUID(), name: "Ноги", definition: TemplateDefinition())
        var store = Self.seeded()
        store.templates = [own]
        let plan = Import.plan(first, store: store)
        #expect(plan.templates[0].status == .new && plan.templates[0].name == "Ноги 2")
        let after = Self.applied(plan.operations(), to: store)
        #expect(Import.plan(first, store: after).isAlreadyTaken)
    }

    // MARK: Sessions (decisions 8, 27)

    @Test func sessionsFollowTheCoachUnlessDone() throws {
        let first = try Self.fixture("full")
        var store = Self.taken(first, into: Self.seeded())
        let runID = first.sessions[1].id
        // The trainee moved the legs session and ran the 5 km.
        store.sessions[0].day = CalendarDay(year: 2026, month: 12, day: 9)
        store.sessions[1].isDone = true
        store.sessions[1].day = CalendarDay(year: 2026, month: 12, day: 11)
        let plan = Import.plan(first, store: store)
        #expect(plan.sessions.map(\.action) == [.update, .keepDone])
        let after = Self.applied(plan.operations(), to: store)
        #expect(after.sessions[0].day == CalendarDay(year: 2026, month: 12, day: 8))
        #expect(after.sessions.first { $0.id == runID }?.day == CalendarDay(year: 2026, month: 12, day: 11))
    }

    @Test func deletedSessionIsMadeAgain() throws {
        let first = try Self.fixture("full")
        var store = Self.taken(first, into: Self.seeded())
        store.sessions.removeFirst()
        #expect(Import.plan(first, store: store).sessions.map(\.action) == [.create, .unchanged])
    }

    @Test func sessionOfAKeptMineTemplateGoesToTheCoachsCopy() throws {
        let first = try Self.fixture("full")
        var store = Self.edited(Self.taken(first, into: Self.seeded())) { $0.name = "Мои ноги" }
        store.sessions.removeAll()
        let plan = Import.plan(Self.coachChanged(first), store: store)
        let operations = plan.operations(choices: [Self.legsID: .keepMine])
        let created = operations.compactMap { op -> Import.PlannedSession? in
            if case .createSession(let s) = op { s } else { nil }
        }
        #expect(created[0].templateID == Self.legsID)
        #expect(created[0].name == "Ноги + кор")
    }

    // MARK: Limits

    @Test func tooManyTemplatesIsRefused() throws {
        var store = Self.seeded()
        store.templates = (0..<Limits.maxTemplates).map { .init(id: UUID(), name: "Т\($0)", definition: TemplateDefinition()) }
        #expect(Import.plan(try Self.fixture("minimal"), store: store).limitProblem == .templates)
    }
}
