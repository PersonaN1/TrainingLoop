import Foundation
import SwiftData
import Testing
@testable import TrainingLoop
import TrainingLoopCore

/// Calendar sessions and the workouts that count for them (SPEC D26).
@MainActor
struct SessionTests {
    let store: TestStore
    let controller: WorkoutController
    let today = CalendarDay(.now, calendar: .current)

    init() throws {
        store = try TestStore()
        let settings = AppSettings(defaults: UserDefaults(suiteName: "TrainingLoopTests.\(UUID().uuidString)")!)
        settings.showOnLockScreen = false
        settings.autoStartRest = false
        settings.soundSet = nil
        controller = WorkoutController(settings: settings, context: store.context,
                                       fileURL: URL.temporaryDirectory.appending(path: "workout-\(UUID().uuidString).json"))
    }

    private func template(_ name: String = "Legs") -> Template {
        let template = Template(name: name, definition: TestStore.contents(store.exercise(name).id, weightKg: 60,
                                                                            reps: 5, sets: 2), sortIndex: 0)
        store.context.insert(template)
        store.context.saveOrReport()
        return template
    }

    private func session(_ template: Template?, day: CalendarDay? = nil, minute: Int? = nil,
                         name: String = "Legs") -> Session {
        let session = Session(day: day ?? today, minuteOfDay: minute, name: name, templateID: template?.id)
        store.context.insert(session)
        store.context.saveOrReport()
        return session
    }

    private func tickAndSave() throws {
        let workout = try #require(controller.workout)
        if let set = workout.items.first?.exercises.first?.sets.first {
            controller.toggle(set.id)
        } else {
            // A free workout has nothing to tick: give it one exercise.
            controller.addExercises([store.exercise("Plank").id], context: store.context)
            controller.toggle(try #require(controller.workout).items[0].exercises[0].sets[0].id)
        }
        try controller.save(name: workout.name, note: "", endedAt: .now, updateTemplate: false,
                            saveAsTemplate: false, context: store.context)
    }

    @Test func startingFromTheSessionLinksTheRecord() throws {
        let legs = template()
        let planned = session(legs)
        controller.start(planned, context: store.context)
        #expect(controller.workout?.sessionID == planned.id)
        #expect(controller.workout?.templateID == legs.id)
        try tickAndSave()
        let record = try #require(try store.context.fetch(FetchDescriptor<Workout>()).first)
        #expect(record.sessionID == planned.id)
    }

    @Test func templateStartedOutsideTheCalendarCountsForTodaysSession() throws {
        let legs = template()
        let evening = session(legs, minute: 18 * 60)
        let untimed = session(legs)
        controller.start(legs, context: store.context)
        // Sessions without a time come first in the day.
        #expect(controller.workout?.sessionID == untimed.id)
        try tickAndSave()
        // The next start of the same template takes the next open session.
        controller.start(legs, context: store.context)
        #expect(controller.workout?.sessionID == evening.id)
    }

    @Test func otherTemplatesAndOtherDaysDoNotCount() {
        let legs = template()
        let back = template("Back")
        _ = session(legs, day: today.adding(days: 1, calendar: .current))
        controller.start(back, context: store.context)
        #expect(controller.workout?.sessionID == nil)
        controller.discard()
        controller.start(legs, context: store.context)
        #expect(controller.workout?.sessionID == nil)
    }

    @Test func sessionWithoutTemplateStartsAFreeWorkoutUnderItsName() throws {
        let stretching = session(nil, name: "Stretching")
        controller.start(stretching, context: store.context)
        #expect(controller.workout?.name == "Stretching")
        #expect(controller.workout?.templateID == nil)
        #expect(controller.workout?.sessionID == stretching.id)
    }

    @Test func sessionWhoseTemplateIsGoneKeepsItsID() throws {
        let legs = template()
        let planned = session(legs)
        store.context.delete(legs)
        store.context.saveOrReport()
        controller.start(planned, context: store.context)
        #expect(controller.workout?.name == "Legs")
        #expect(controller.workout?.items.isEmpty == true)
        #expect(planned.templateID != nil)
    }
}
