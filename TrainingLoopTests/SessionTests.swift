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

    @Test func snapshotShowsStatusesAndDots() throws {
        let legs = template()
        let yesterday = today.adding(days: -1, calendar: .current)
        let done = session(legs)
        let missed = session(legs, day: yesterday)
        controller.start(done, context: store.context)
        try tickAndSave()
        let workouts = try store.context.fetch(FetchDescriptor<Workout>())
        let snapshot = ScheduleSnapshot(sessions: [done, missed], workouts: workouts, templates: [legs])
        #expect(snapshot.status(of: done) == .conducted)
        #expect(snapshot.status(of: missed) == .missed)
        #expect(snapshot.mark(on: today) == .done)
        #expect(snapshot.mark(on: yesterday) == .missed)
        #expect(snapshot.otherWorkouts(on: today).isEmpty)
        #expect(snapshot.title(of: missed) == "Legs")
    }

    @Test func movedSessionShowsItsWorkoutOnTheWorkoutsDay() throws {
        let legs = template()
        let tomorrow = today.adding(days: 1, calendar: .current)
        let ahead = session(legs, day: tomorrow)
        controller.start(ahead, context: store.context)
        try tickAndSave()
        let workouts = try store.context.fetch(FetchDescriptor<Workout>())
        let snapshot = ScheduleSnapshot(sessions: [ahead], workouts: workouts, templates: [legs])
        #expect(snapshot.status(of: ahead) == .moved)
        #expect(snapshot.workoutDay(of: ahead) == today)
        #expect(snapshot.otherWorkouts(on: today).count == 1)
        #expect(snapshot.mark(on: today) == .done)
    }

    @Test func deletingATemplateKeepsTheSessionsNameAndID() {
        let legs = template()
        let planned = session(legs, name: "")
        #expect(store.context.sessionCount(template: legs.id) == 1)
        store.context.delete(ids: [legs.persistentModelID])
        #expect(planned.name == "Legs")
        #expect(planned.templateID == legs.id)
    }

    @Test func copiesOfASessionMergeWithTheLatestEdit() throws {
        let id = UUID()
        let first = Session(day: today, name: "Legs")
        first.id = id
        first.createdAt = .now.addingTimeInterval(-100)
        first.updatedAt = .now.addingTimeInterval(-100)
        let second = Session(day: today.adding(days: 2, calendar: .current), name: "Legs")
        second.id = id
        second.updatedAt = .now
        store.context.insert(first)
        store.context.insert(second)
        store.context.saveOrReport()
        Deduplication.run(store.context)
        let left = try store.context.fetch(FetchDescriptor<Session>())
        #expect(left.count == 1)
        #expect(left.first?.createdAt == first.createdAt)
        #expect(left.first?.day == today.adding(days: 2, calendar: .current))
    }

    @Test func pastWorkoutWithoutSessionIsOfferedForCounting() throws {
        let yesterday = today.adding(days: -1, calendar: .current)
        let workout = Workout(name: "Run", startedAt: yesterday.date(in: .current).addingTimeInterval(3600))
        workout.isActive = false
        store.context.insert(workout)
        store.context.saveOrReport()
        #expect(store.context.unlinkedWorkouts(on: yesterday).map(\.name) == ["Run"])
        #expect(store.context.unlinkedWorkouts(on: today).isEmpty)
    }
}
