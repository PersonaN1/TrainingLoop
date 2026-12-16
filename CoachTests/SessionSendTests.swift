import Foundation
import SwiftData
import Testing
import TrainingLoopCore
@testable import Coach

@MainActor
struct SessionSendTests {
    /// Held for the test's life: `mainContext` doesn't keep its container.
    let container: ModelContainer
    private let client = UUID()
    private let thursday = CalendarDay(year: 2026, month: 12, day: 17)

    init() throws {
        container = try ModelContainer(
            for: Schema(versionedSchema: CoachSchemaV1.self),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    private var context: ModelContext { container.mainContext }

    private func squat() throws -> Exercise {
        let exercise = Exercise(builtin: try #require(BuiltinExercises.exercise(number: 1)))
        context.insert(exercise)
        return exercise
    }

    private func template(_ name: String, _ exercise: Exercise, reps: Int = 10, index: Int = 0) -> Template {
        let template = Template(name: name, definition: TemplateDefinition(items: [
            .exercise(TemplateExercise(exerciseID: exercise.id, sets: [PlannedSet(reps: reps)], restSeconds: 90)),
        ]), sortIndex: index)
        context.insert(template)
        return template
    }

    private func session(_ template: Template?, day: CalendarDay? = nil, name: String = "Run") -> ClientSession {
        let session = ClientSession(clientID: client, day: day ?? thursday, minuteOfDay: 18 * 60,
                                    name: template?.name ?? name, templateID: template?.id)
        context.insert(session)
        return session
    }

    @Test func sessionsGoWithTheirTemplatesAndNamesWithoutOne() throws {
        let squat = try squat()
        let legs = template("Legs", squat), arms = template("Arms", squat, index: 1)
        let withTemplate = session(legs)
        let free = session(nil, day: thursday.adding(days: 1, calendar: .current))
        let used = CoachShipment.templates(of: [free, withTemplate], among: [arms, legs])
        #expect(used.map(\.name) == ["Legs"])

        let shipment = CoachShipment.make(templates: used, sessions: [free, withTemplate],
                                          exercise: { $0 == squat.id ? squat : nil },
                                          coachName: "Ivan", coachID: UUID(), comment: "")
        let link = try ShipmentCodec.link(for: shipment)
        let back = try ShipmentCodec.shipment(from: try #require(URL(string: link)))
        // Format 2 turns IDs into the coach's IDs at the client; what matters is that references hold.
        #expect(back.sessions.count == 2)
        let sentWithTemplate = try #require(back.sessions.first { $0.templateID != nil })
        let sentFree = try #require(back.sessions.first { $0.templateID == nil })
        #expect(sentWithTemplate.templateID == back.templates.first?.id)
        #expect(back.templates.map(\.name) == ["Legs"])
        #expect(sentWithTemplate.minuteOfDay == 18 * 60)
        #expect(sentFree.name == "Run")
    }

    @Test func aSessionWhoseTemplateDoesNotGoKeepsItsName() throws {
        let legs = template("Legs", try squat())
        let alone = session(legs)
        let shipment = CoachShipment.make(templates: [], sessions: [alone], exercise: { _ in nil },
                                          coachName: "", coachID: nil, comment: "")
        #expect(shipment.sessions.first?.templateID == nil)
        #expect(shipment.sessions.first?.name == "Legs")
    }

    @Test func statusFollowsTheFingerprint() throws {
        let squat = try squat()
        let legs = template("Legs", squat)
        let planned = session(legs)
        let exercise: (UUID) -> Exercise? = { $0 == squat.id ? squat : nil }
        func now() -> String? { CoachShipment.fingerprint(of: planned, template: legs, exercise: exercise) }

        #expect(SendStatus(planned, fingerprint: now()) == .notSent)
        planned.markSent(now())
        let sentAt = try #require(planned.sentAt)
        #expect(SendStatus(planned, fingerprint: now()) == .sent(sentAt))

        // Moving the session changes it; moving it back clears the mark.
        planned.minuteOfDay = 19 * 60
        #expect(SendStatus(planned, fingerprint: now()) == .changed)
        planned.minuteOfDay = 18 * 60
        #expect(SendStatus(planned, fingerprint: now()) == .sent(sentAt))

        // Editing the template marks its sent sessions.
        legs.definition = TemplateDefinition(items: [
            .exercise(TemplateExercise(exerciseID: squat.id, sets: [PlannedSet(reps: 12)], restSeconds: 90)),
        ])
        #expect(SendStatus(planned, fingerprint: now()) == .changed)
        #expect(SendStatus(planned, fingerprint: now()).needsSending)

        planned.markSent(nil)
        #expect(planned.sentAt == nil)
        #expect(SendStatus(planned, fingerprint: now()) == .notSent)
    }

    @Test func titleNamesTheDays() {
        let friday = thursday.adding(days: 1, calendar: .current)
        let title = CoachShipment.sessionsTitle(days: [friday, thursday])
        #expect(title.hasSuffix(":"))
        #expect(title.contains("17"))
        #expect(title.contains("18"))
        #expect(SessionFormat.week([thursday]) == SessionFormat.day(thursday))
    }
}
