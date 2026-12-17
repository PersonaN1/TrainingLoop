import Foundation
import SwiftData
import Testing
import TrainingLoopCore
@testable import Coach

@MainActor
struct CoachShipmentTests {
    /// Held for the test's life: `mainContext` doesn't keep its container.
    let container: ModelContainer

    init() throws {
        container = try ModelContainer(
            for: Schema(versionedSchema: CoachSchemaV1.self),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    private var context: ModelContext { container.mainContext }

    private func builtin(_ number: Int) throws -> Exercise {
        let exercise = Exercise(builtin: try #require(BuiltinExercises.exercise(number: number)))
        context.insert(exercise)
        return exercise
    }

    private func custom(_ name: String) -> Exercise {
        let exercise = Exercise(name: name, measure: .reps, weighted: true, primaryGroup: .legs, equipment: .kettlebell)
        context.insert(exercise)
        return exercise
    }

    private func lookup(_ exercises: [Exercise]) -> (UUID) -> Exercise? {
        { id in exercises.first { $0.id == id } }
    }

    private func item(_ exercise: Exercise, reps: Int = 10) -> TemplateExercise {
        TemplateExercise(exerciseID: exercise.id, sets: [PlannedSet(reps: reps)], restSeconds: 90)
    }

    @Test func builtinGoesByNumberAndCustomOnceInFull() throws {
        let squat = try builtin(1)
        let swing = custom("Swing")
        let legs = Template(name: "Legs", definition: TemplateDefinition(items: [
            .exercise(item(squat)), .exercise(item(swing)),
        ]), sortIndex: 0)
        let more = Template(name: "More", definition: TemplateDefinition(items: [
            .superset(TemplateSuperset(exercises: [item(swing, reps: 15), item(squat, reps: 5)],
                                       restWithinSeconds: 0, restAfterSeconds: 120)),
        ]), sortIndex: 1)

        let shipment = CoachShipment.make(templates: [legs, more], exercise: lookup([squat, swing]),
                                          coachName: "Ivan", coachID: UUID(), comment: "  no jumps \n")
        #expect(shipment.customExercises.map(\.name) == ["Swing"])
        #expect(shipment.customExercises.first?.equipment == .kettlebell)
        #expect(shipment.templates.map(\.id) == [legs.id, more.id])
        #expect(shipment.templates[0].exercises.map(\.ref) == [.builtin(1), .custom(0)])
        #expect(shipment.templates[1].exercises.map(\.ref) == [.custom(0), .builtin(1)])
        #expect(shipment.comment == "no jumps")

        // What TrainingLoop reads back from the link is what was sent.
        let link = try ShipmentCodec.link(for: shipment)
        let read = try ShipmentCodec.shipment(from: try #require(URL(string: link)))
        #expect(read.templates.map(\.name) == ["Legs", "More"])
        #expect(read.templates[1].items.count == 1)
        #expect(read.coachName == "Ivan")
    }

    @Test func missingExerciseIsLeftOutAndAOneExerciseSupersetBecomesAnExercise() throws {
        let squat = try builtin(1)
        let gone = custom("Gone")
        let template = Template(name: "T", definition: TemplateDefinition(items: [
            .exercise(item(gone)),
            .superset(TemplateSuperset(exercises: [item(squat), item(gone)], restWithinSeconds: 0, restAfterSeconds: 60)),
        ]), sortIndex: 0)

        let shipment = CoachShipment.make(templates: [template], exercise: lookup([squat]),
                                          coachName: "Ivan", coachID: nil, comment: "")
        #expect(shipment.comment == nil)
        #expect(shipment.customExercises.isEmpty)
        #expect(shipment.templates[0].items == [
            .exercise(Shipment.Exercise(ref: .builtin(1), sets: [PlannedSet(reps: 10)], restSeconds: 90)),
        ])
    }

    @Test func messageNamesTheTemplatesAboveTheLink() {
        let link = "https://example.org/s#x"
        #expect(CoachShipment.message(templateNames: ["Legs"], link: link, locale: Locale(identifier: "ru_RU")).hasSuffix("«Legs»:\n" + link))
        #expect(CoachShipment.message(templateNames: ["Legs", "Arms"], link: link, locale: Locale(identifier: "ru_RU")).contains("«Arms»"))
        #expect(CoachShipment.quoted("Arms", locale: Locale(identifier: "en_US")) == "“Arms”")
    }

    @Test func telegramLinkOpensTheChatWithTheTextTypedIn() throws {
        let url = try #require(CoachShipment.telegramURL(username: "anna_k", text: "Hi + link\nhttps://a.b/s#x"))
        #expect(url.absoluteString.hasPrefix("https://t.me/anna_k?text="))
        let text = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value
        #expect(text == "Hi + link\nhttps://a.b/s#x")
        #expect(url.absoluteString.contains("%2B"))
        #expect(CoachShipment.telegramURL(username: "", text: "x") == nil)
    }
}
