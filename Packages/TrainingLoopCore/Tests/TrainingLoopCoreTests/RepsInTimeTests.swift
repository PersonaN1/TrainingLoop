import Foundation
import Testing
@testable import TrainingLoopCore

/// Reps in a set time and the set timer (SPEC D27).
struct RepsInTimeTests {
    private let day = Date(timeIntervalSince1970: 1_800_000_000)
    private func date(_ days: Int) -> Date { day.addingTimeInterval(Double(days) * 86_400) }

    @Test func fittingKeepsBothValues() {
        let set = PlannedSet(reps: 25, seconds: 60, weightKg: 16)
        #expect(set.fitted(measure: .repsAndTime, weighted: true) == set)
        #expect(set.fitted(measure: .reps, weighted: true).seconds == nil)
        #expect(set.fitted(measure: .time, weighted: false).reps == nil)
        #expect(PlannedSet.default(for: .repsAndTime) == PlannedSet(seconds: 60))
    }

    @Test func tickNeedsRepsAndTime() {
        let timeOnly = ActiveWorkout.SetRow(planned: PlannedSet(seconds: 60), previous: nil)
        #expect(!timeOnly.canTick(measure: .repsAndTime))
        #expect(timeOnly.canTick(measure: .time))
        let both = ActiveWorkout.SetRow(planned: PlannedSet(seconds: 60), previous: PlannedSet(reps: 20, seconds: 45))
        #expect(both.canTick(measure: .repsAndTime))
        #expect(both.value == PlannedSet(reps: 20, seconds: 60))
    }

    @Test func recordsArePerTime() {
        var bests = PersonalBests(workouts: [[PlannedSet(reps: 25, seconds: 60), PlannedSet(reps: 22, seconds: 45)]])
        // More reps in a longer time beat nothing of the shorter one.
        #expect(bests.add(PlannedSet(reps: 40, seconds: 90)).isEmpty)
        #expect(bests.add(PlannedSet(reps: 24, seconds: 45)) == [.repsIn(seconds: 45)])
        #expect(bests.add(PlannedSet(reps: 25, seconds: 60)).isEmpty)
        #expect(bests.values[.seconds] == nil)
        #expect(bests.values[.reps] == nil)
    }

    @Test func weightedRecordIsTheSetVolume() {
        var bests = PersonalBests(workouts: [[PlannedSet(reps: 25, seconds: 60, weightKg: 16)]])
        // The same reps with a heavier kettlebell.
        #expect(bests.add(PlannedSet(reps: 25, seconds: 60, weightKg: 20)) == [.setVolumeIn(seconds: 60)])
        #expect(bests.values[.weight] == nil)
        #expect(bests.values[.setVolumeIn(seconds: 60)] == 500)
    }

    @Test func chartAndTimesByFrequency() {
        let stats = ExerciseStats(sessions: [
            .init(date: date(0), sets: [PlannedSet(reps: 18, seconds: 30)]),
            .init(date: date(2), sets: [PlannedSet(reps: 24, seconds: 45)]),
            .init(date: date(4), sets: [PlannedSet(reps: 29, seconds: 60)]),
            .init(date: date(7), sets: [PlannedSet(reps: 25, seconds: 45), PlannedSet(reps: 21, seconds: 45)]),
            .init(date: date(9), sets: [PlannedSet(reps: 20, seconds: 30)]),
        ])
        #expect(stats.points(.maxReps, seconds: 45).map(\.value) == [24, 25])
        #expect(stats.points(.maxReps, seconds: 45).last?.isRecord == true)
        let times = stats.times()
        // 45 s twice; 30 s twice too, but 30 s last — the latest wins a tie.
        #expect(times.map(\.seconds) == [30, 45, 60])
        #expect(times[0].best.value == 20)
        #expect(stats.times(since: date(3)).map(\.workoutCount) == [1, 1, 1])
        #expect(stats.estimatedMax == nil)
    }

    @Test func weightedTimeBestIsVolume() {
        let stats = ExerciseStats(sessions: [
            .init(date: date(0), sets: [PlannedSet(reps: 30, seconds: 60)]),
            .init(date: date(1), sets: [PlannedSet(reps: 25, seconds: 60, weightKg: 16)]),
        ])
        let best = stats.times()[0]
        #expect(best.isVolume)
        #expect(best.best.value == 400)
        #expect(stats.points(.bestSetVolume, seconds: 60).map(\.value) == [400])
        #expect(stats.estimatedMax == nil)
    }

    @Test func catalogBestIsTheMostDoneTime() {
        let sets = [
            PerformedSet(reps: 40, seconds: 90, workoutStartedAt: date(0)),
            PerformedSet(reps: 25, seconds: 60, workoutStartedAt: date(1)),
            PerformedSet(reps: 27, seconds: 60, workoutStartedAt: date(2)),
        ]
        #expect(ExerciseSummary(sets: sets, measure: .repsAndTime).best == .repsIn(reps: 27, seconds: 60, kg: nil))
    }

    @Test func setTimerElapsed() {
        let timer = ActiveWorkout.SetTimer(setID: UUID(), startedAt: day, targetSeconds: 60)
        #expect(timer.elapsedSeconds(at: day.addingTimeInterval(48.4)) == 48)
        #expect(timer.left(at: day.addingTimeInterval(72)) == -12)
        var stopped = timer
        stopped.stoppedAt = day.addingTimeInterval(30)
        #expect(stopped.elapsedSeconds(at: day.addingTimeInterval(100)) == 30)
    }

    @Test func oldWorkoutFileHasNoTimer() throws {
        let workout = ActiveWorkout(name: "Old", startedAt: day)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(workout)) as! [String: Any]
        json["setTimer"] = nil
        let decoded = try JSONDecoder().decode(ActiveWorkout.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.setTimer == nil)
    }
}

@Test func templateCardShowsTheTimeOfRepsInTime() {
    // Saved from a workout: reps are the result, the card shows the planned time (D27).
    let summary = SetsSummary([PlannedSet(reps: 25, seconds: 60), PlannedSet(reps: 22, seconds: 60)])
    #expect(summary.value == .seconds(60...60))
    #expect(SetsSummary([PlannedSet(reps: 8)]).value == .reps(8...8))
}
