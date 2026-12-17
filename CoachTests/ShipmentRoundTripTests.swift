import Foundation
import SwiftData
import Testing
import TrainingLoopCore
@testable import Coach

/// Coach → link → TrainingLoop: what the coach builds is what `ShipmentImport` (TrainingLoop's rules, SPEC D29)
/// would store, and a second link updates rather than duplicates.
@MainActor
struct ShipmentRoundTripTests {
    /// Held for the test's life: `mainContext` doesn't keep its container.
    let container: ModelContainer
    private let clientID = UUID()
    private let coachID = UUID()
    private let thursday = CalendarDay(year: 2026, month: 12, day: 17)

    private func day(_ offset: Int) -> CalendarDay {
        thursday.adding(days: offset, calendar: Calendar(identifier: .gregorian))
    }

    init() throws {
        container = try ModelContainer(
            for: Schema(versionedSchema: CoachSchemaV1.self),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    private var context: ModelContext { container.mainContext }

    private func builtin(_ match: (BuiltinExercise) -> Bool) throws -> Exercise {
        let found = BuiltinExercises.all.first(where: match)
        let exercise = Exercise(builtin: try #require(found))
        context.insert(exercise)
        return exercise
    }

    private func lookup() -> (UUID) -> Exercise? {
        let lookup = ExerciseLookup((try? context.fetch(FetchDescriptor<Exercise>())) ?? [])
        return { lookup[$0] }
    }

    /// Coach → link → what TrainingLoop reads.
    private func sent(_ templates: [Template], _ sessions: [ClientSession] = [], comment: String = "") throws
        -> (link: String, plan: (ShipmentImport.Store) -> ShipmentImport.Plan) {
        let shipment = CoachShipment.make(templates: templates, sessions: sessions, exercise: lookup(),
                                          coachName: "Ivan Petrov", coachID: coachID, comment: comment)
        let link = try ShipmentCodec.link(for: shipment)
        let read = try ShipmentCodec.shipment(from: try #require(URL(string: link)))
        return (link, { ShipmentImport.plan(read, store: $0) })
    }

    /// The store after taking `plan` in, as TrainingLoop applies it.
    private func taken(_ plan: ShipmentImport.Plan, into store: ShipmentImport.Store = .init()) -> ShipmentImport.Store {
        var store = store
        for operation in plan.operations() {
            switch operation {
            case .createBuiltinExercise(let builtin):
                store.exercises.append(.init(id: builtin.exerciseID, builtinKey: builtin.key, names: [builtin.key],
                                             measure: builtin.measure, weighted: builtin.weighted, bySide: builtin.bySide))
            case .createExercise(let id, let custom):
                store.exercises.append(.init(id: id, names: [custom.name], measure: custom.measure,
                                             weighted: custom.weighted, bySide: custom.bySide))
            case .createTemplate(let id, let name, let definition, let received),
                 .replaceTemplate(let id, let name, let definition, let received):
                store.templates.removeAll { $0.id == id }
                store.templates.append(.init(id: id, name: name, definition: definition, received: received))
            case .createSession(let session), .updateSession(let session):
                store.sessions.removeAll { $0.id == session.id }
                store.sessions.append(.init(id: session.id, day: session.day, minuteOfDay: session.minuteOfDay,
                                            templateID: session.templateID, name: session.name,
                                            coachName: plan.coachName, coachID: plan.coachID))
            case .showExercise, .restoreExercise, .detachTemplate:
                break
            }
        }
        return store
    }

    @Test func templateWithWeightsTimesSidesAndCustomsArrivesAsBuilt() throws {
        let weighted = try builtin { $0.measure == .reps && $0.weighted && !$0.bySide }
        let timed = try builtin { $0.measure == .time && !$0.weighted }
        let sided = try builtin { $0.bySide && $0.weighted && $0.measure == .reps }
        let swing = Exercise(name: "Swing KB", measure: .repsAndTime, weighted: true, primaryGroup: .legs,
                             equipment: .kettlebell)
        context.insert(swing)
        let template = Template(name: "Ноги & спина", definition: TemplateDefinition(items: [
            .exercise(TemplateExercise(exerciseID: weighted.id, sets: [
                PlannedSet(reps: 8, weightKg: 62.5), PlannedSet(reps: 6, weightKg: 70),
            ], restSeconds: 120)),
            .exercise(TemplateExercise(exerciseID: timed.id, sets: [PlannedSet(seconds: 45)], restSeconds: 60)),
            .superset(TemplateSuperset(exercises: [
                TemplateExercise(exerciseID: sided.id, sets: [
                    PlannedSet(reps: 10, weightKg: 12, bothSides: true, right: .init(reps: 8, weightKg: 10)),
                ], restSeconds: 0),
                TemplateExercise(exerciseID: swing.id, sets: [PlannedSet(reps: 15, seconds: 40, weightKg: 16)],
                                 restSeconds: 0),
            ], restWithinSeconds: 15, restAfterSeconds: 90)),
        ]), sortIndex: 0)
        context.insert(template)

        let (link, plan) = try sent([template], comment: "  Без прыжков  ")
        #expect(ShipmentCodec.zone(of: link) == .green)
        let result = plan(.init())
        #expect(result.coachName == "Ivan Petrov")
        #expect(result.coachID == coachID)
        #expect(result.comment == "Без прыжков")

        let step = try #require(result.templates.first)
        #expect(result.templates.count == 1)
        #expect(step.status == .new)
        #expect(step.name == "Ноги & спина")
        // The coach's ID stays apart from the one the trainee keeps (format 2, under the coach).
        #expect(step.id != template.id)

        // Built-in exercises are the same rows in both apps; the custom one is created with its attributes.
        let custom = try #require(result.exercises.first { $0.custom != nil })
        #expect(custom.action == .create)
        #expect(custom.custom?.name == "Swing KB")
        #expect(custom.custom?.measure == .repsAndTime)
        #expect(custom.custom?.equipment == .kettlebell)
        let ids = result.exercises.filter { $0.builtin != nil }.map(\.exerciseID)
        #expect(Set(ids) == [weighted.id, timed.id, sided.id])

        // Sets, rests and the superset as the coach built them; the custom exercise mapped to its new row.
        let expected = TemplateDefinition(items: template.definition.items.map { item in
            guard case .superset(var superset) = item else { return item }
            superset.exercises[1].exerciseID = custom.exerciseID
            return .superset(superset)
        })
        #expect(step.definition.hasSameContent(as: expected))
    }

    @Test func sessionsLandOnTheirDaysAndTimesWithOrWithoutTemplate() throws {
        let squat = try builtin { $0.measure == .reps && $0.weighted }
        let legs = Template(name: "Legs", definition: TemplateDefinition(items: [
            .exercise(TemplateExercise(exerciseID: squat.id, sets: [PlannedSet(reps: 5, weightKg: 100)], restSeconds: 180)),
        ]), sortIndex: 0)
        context.insert(legs)
        let evening = ClientSession(clientID: clientID, day: thursday, minuteOfDay: 19 * 60 + 30, name: "Legs",
                                    templateID: legs.id)
        let morning = ClientSession(clientID: clientID, day: day(2), minuteOfDay: nil, name: "Run 5 km")
        let midnight = ClientSession(clientID: clientID, day: day(7), minuteOfDay: 0, name: "Legs",
                                     templateID: legs.id)
        for session in [evening, morning, midnight] { context.insert(session) }

        let (_, plan) = try sent(CoachShipment.templates(of: [evening, morning, midnight], among: [legs]),
                                 [evening, morning, midnight])
        let result = plan(.init())
        let templateID = try #require(result.templates.first?.id)
        let sessions: [CalendarDay: ShipmentImport.PlannedSession] = Dictionary(
            uniqueKeysWithValues: result.sessions.map { ($0.session.day, $0.session) })
        #expect(result.sessions.allSatisfy { $0.action == ShipmentImport.SessionStep.Action.create })

        let first = try #require(sessions[thursday])
        #expect(first.minuteOfDay == 19 * 60 + 30)
        #expect(first.templateID == templateID)
        #expect(first.name == "Legs")
        let run = try #require(sessions[day(2)])
        #expect(run.minuteOfDay == nil)
        #expect(run.templateID == nil)
        #expect(run.name == "Run 5 km")
        let next = try #require(sessions[day(7)])
        #expect(next.minuteOfDay == 0)
        #expect(next.templateID == templateID)
        // Two sessions of one template stay two sessions.
        #expect(Set(result.sessions.map { $0.id }).count == 3)
    }

    @Test func sameLinkTwiceIsAlreadyTakenAndAnEditIsTheCoachsChange() throws {
        let squat = try builtin { $0.measure == .reps && $0.weighted }
        let legs = Template(name: "Legs", definition: TemplateDefinition(items: [
            .exercise(TemplateExercise(exerciseID: squat.id, sets: [PlannedSet(reps: 5, weightKg: 100)], restSeconds: 180)),
        ]), sortIndex: 0)
        context.insert(legs)
        let session = ClientSession(clientID: clientID, day: thursday, minuteOfDay: 18 * 60, name: "Legs",
                                    templateID: legs.id)
        context.insert(session)

        let first = try sent([legs], [session]).plan(.init())
        let store = taken(first)
        #expect(store.templates.count == 1)
        #expect(store.sessions.count == 1)

        // Opened again: nothing new.
        #expect(try sent([legs], [session]).plan(store).isAlreadyTaken)

        // The coach edits the template and moves the session: the same IDs, "the coach changed", updated.
        legs.definition = TemplateDefinition(items: [
            .exercise(TemplateExercise(exerciseID: squat.id, sets: [PlannedSet(reps: 5, weightKg: 105)], restSeconds: 180)),
        ])
        session.day = day(1)
        session.minuteOfDay = 7 * 60
        let second = try sent([legs], [session]).plan(store)
        #expect(second.templates.map(\.status) == [.changedByCoach])
        #expect(second.templates.first?.id == store.templates.first?.id)
        #expect(second.sessions.map(\.action) == [.update])
        let after = taken(second, into: store)
        #expect(after.templates.count == 1)
        #expect(after.sessions.count == 1)
        #expect(after.sessions.first?.day == day(1))
        #expect(after.sessions.first?.minuteOfDay == 7 * 60)
        #expect(after.templates.first?.definition.exercises.first?.sets.first?.weightKg == 105)
    }

    @Test func templateDeletedInCoachSendsItsSessionsByName() throws {
        let squat = try builtin { $0.measure == .reps && $0.weighted }
        let legs = Template(name: "Legs", definition: TemplateDefinition(items: [
            .exercise(TemplateExercise(exerciseID: squat.id, sets: [PlannedSet(reps: 5)], restSeconds: 180)),
        ]), sortIndex: 0)
        context.insert(legs)
        context.insert(ClientTemplate(clientID: clientID, templateID: legs.id))
        let session = ClientSession(clientID: clientID, day: thursday, name: "Legs", templateID: legs.id)
        context.insert(session)
        context.deleteTemplate(legs)

        let result = try sent([], [session]).plan(.init())
        #expect(result.templates.isEmpty)
        #expect(result.sessions.first?.session.templateID == nil)
        #expect(result.sessions.first?.session.name == "Legs")
    }
}
