import Foundation
import Testing
@testable import TrainingLoopCore

/// Reps in a set time over a long generated history, checked against a plain recount (SPEC D27).
struct RepsInTimeStressTests {
    private static let day = Date(timeIntervalSince1970: 1_800_000_000)

    /// A fixed pseudo-random sequence, so a failure repeats.
    private struct Generator {
        var state: UInt64
        mutating func next(_ range: ClosedRange<Int>) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return range.lowerBound + Int((state >> 33) % UInt64(range.count))
        }
        mutating func chance(_ percent: Int) -> Bool { next(0...99) < percent }
    }

    /// `count` workouts every 1–3 days: 1–5 sets each, times rotating with a long tail, some with a
    /// kettlebell, some split by side, some with a side left empty.
    private static func history(seed: UInt64, count: Int, weighted: Bool, split: Bool) -> [ExerciseStats.Session] {
        var random = Generator(state: seed)
        let times = [60, 60, 60, 45, 45, 30, 30, 90, 120, 20, 15, 1, 3599]
        var date = day
        return (0..<count).map { _ in
            date = date.addingTimeInterval(Double(random.next(1...3)) * 86_400)
            let sets = (0..<random.next(1...5)).map { _ -> PlannedSet in
                let seconds = times[random.next(0...times.count - 1)]
                let reps = random.chance(3) ? 0 : random.next(1...60)
                let kg: Double? = weighted && random.chance(70) ? Double(random.next(2...12) * 4) : nil
                guard split, random.chance(30) else { return PlannedSet(reps: reps, seconds: seconds, weightKg: kg) }
                let rightReps: Int? = random.chance(15) ? nil : random.next(1...60)
                let rightSeconds: Int? = random.chance(15) ? nil : seconds
                return PlannedSet(reps: reps, seconds: seconds, weightKg: kg,
                                  right: .init(reps: rightReps, seconds: rightSeconds, weightKg: kg))
            }
            return ExerciseStats.Session(date: date, sets: sets)
        }
    }

    // MARK: The plain recount

    /// The best of each per-time metric in one workout, on the better side.
    private static func bests(of sets: [PlannedSet]) -> [RecordMetric: Double] {
        var result: [RecordMetric: Double] = [:]
        for set in sets {
            for side in set.sides {
                guard let reps = side.reps, reps > 0 else { continue }
                let seconds = side.seconds ?? set.seconds!
                let kg = side.weightKg ?? 0
                let metric: RecordMetric = kg > 0 ? .setVolumeIn(seconds: seconds) : .repsIn(seconds: seconds)
                result[metric] = max(result[metric] ?? 0, kg > 0 ? kg * Double(reps) : Double(reps))
            }
        }
        return result
    }

    private static func volume(of sets: [PlannedSet]) -> Double {
        sets.flatMap(\.sides).reduce(0) { $0 + ($1.weightKg ?? 0) * Double($1.reps ?? 0) }
    }

    @Test(arguments: [(UInt64(1), false, false), (2, true, false), (3, false, true), (4, true, true), (5, true, true)])
    func recordsMatchARecount(seed: UInt64, weighted: Bool, split: Bool) {
        let sessions = Self.history(seed: seed, count: 300, weighted: weighted, split: split)
        let records = PersonalBests.records(of: sessions.map(\.sets))
        var before: [RecordMetric: Double] = [:]
        var bestVolume: Double?
        var recordCount = 0
        for (index, session) in sessions.enumerated() {
            let workout = Self.bests(of: session.sets)
            let expected = Set(workout.filter { metric, value in before[metric].map { value > $0 } ?? false }.keys)
            let lines = records[index].lines.filter { $0.metric != .volume }
            #expect(Set(lines.map(\.metric)) == expected, "workout \(index)")
            #expect(lines.count == expected.count)
            // The set behind each line reached the workout's best of it.
            for line in lines {
                let set = session.sets[line.setIndex!]
                #expect(RecordMetric.values(of: set)[line.metric] == workout[line.metric])
            }
            // Never a record of another measure.
            for line in records[index].lines {
                switch line.metric {
                case .repsIn, .setVolumeIn, .volume: break
                default: Issue.record("unexpected \(line.metric) in workout \(index)")
                }
            }
            let volume = Self.volume(of: session.sets)
            let volumeRecord = volume > 0 && bestVolume.map { volume > $0 + 1e-6 } == true
            #expect(records[index].lines.contains { $0.metric == .volume } == volumeRecord, "volume \(index)")
            if volume > 0 { bestVolume = max(bestVolume ?? 0, volume) }
            for (metric, value) in workout { before[metric] = max(before[metric] ?? 0, value) }
            recordCount += lines.count
        }
        // The data is meant to break records now and then, not never.
        #expect(recordCount > 10)
    }

    @Test(arguments: [UInt64(11), 12, 13])
    func chartAndTimesMatchARecount(seed: UInt64) {
        let sessions = Self.history(seed: seed, count: 200, weighted: true, split: true)
        let stats = ExerciseStats(sessions: sessions)
        let allTimes = Set(sessions.flatMap { $0.sets.compactMap(\.seconds) })
        let times = stats.times()
        #expect(Set(times.map(\.seconds)) == allTimes)

        for time in times {
            let ofTime = stats.sessions.filter { $0.sets.contains { $0.seconds == time.seconds } }
            #expect(time.workoutCount == ofTime.count)
            #expect(time.lastDate == ofTime.last?.date)
            let sides = ofTime.flatMap { $0.sets.filter { $0.seconds == time.seconds }.flatMap(\.sides) }
            let volumes = sides.map { ($0.weightKg ?? 0) * Double($0.reps ?? 0) }
            #expect(time.isVolume == volumes.contains { $0 > 0 })
            let best = time.isVolume ? volumes.max()! : Double(sides.compactMap(\.reps).max() ?? 0)
            #expect(time.best.value == best, "\(time.seconds) s")

            // One point per workout of the time, the most reps of it; the first peak is the record.
            let points = stats.points(.maxReps, seconds: time.seconds)
            let expected = ofTime.compactMap { session -> Double? in
                let reps = session.sets.filter { $0.seconds == time.seconds }.flatMap(\.sides).compactMap(\.reps).max() ?? 0
                return reps > 0 ? Double(reps) : nil
            }
            #expect(points.map(\.value) == expected)
            if let peak = expected.max() {
                #expect(points.filter(\.isRecord).map(\.value) == [peak])
                #expect(points.firstIndex(where: \.isRecord) == expected.firstIndex(of: peak))
            }
        }
        // Most done first, of equals the latest, then the shortest.
        for (lhs, rhs) in zip(times, times.dropFirst()) {
            #expect((lhs.workoutCount, lhs.lastDate, -lhs.seconds) > (rhs.workoutCount, rhs.lastDate, -rhs.seconds))
        }
        // A period keeps its own counts.
        let since = stats.sessions[stats.sessions.count - 20].date
        for time in stats.times(since: since) {
            #expect(time.workoutCount == stats.sessions.suffix(20).filter { $0.sets.contains { $0.seconds == time.seconds } }.count)
        }
        #expect(stats.estimatedMax == nil)
    }

    @Test(arguments: [UInt64(21), 22, 23, 24])
    func catalogPicksTheChartsFirstTime(seed: UInt64) {
        let sessions = Self.history(seed: seed, count: 80, weighted: seed.isMultiple(of: 2), split: false)
        let performed = sessions.flatMap { session in
            session.sets.map { PerformedSet(reps: $0.reps, seconds: $0.seconds, weightKg: $0.weightKg,
                                            workoutStartedAt: session.date) }
        }
        let summary = ExerciseSummary(sets: performed, measure: .repsAndTime)
        let first = ExerciseStats(sessions: sessions).times()[0]
        guard case .repsIn(let reps, let seconds, let kg) = summary.best else {
            Issue.record("no best")
            return
        }
        #expect(seconds == first.seconds)
        #expect(summary.workoutCount == sessions.count)
        if first.isVolume {
            #expect((kg ?? 0) * Double(reps) == first.best.value)
        } else {
            #expect(Double(reps) == first.best.value)
        }
    }

    // MARK: Edge cases

    @Test func firstWorkoutAndNewTimeSetNoRecords() {
        let records = PersonalBests.records(of: [
            [PlannedSet(reps: 20, seconds: 60), PlannedSet(reps: 25, seconds: 60)],
            // 45 s is new: nothing to beat yet.
            [PlannedSet(reps: 30, seconds: 45), PlannedSet(reps: 21, seconds: 60)],
            [PlannedSet(reps: 31, seconds: 45), PlannedSet(reps: 25, seconds: 60), PlannedSet(reps: 26, seconds: 60)],
        ])
        #expect(records[0].isEmpty)
        #expect(records[1].isEmpty)
        #expect(records[2].lines.map(\.metric) == [.repsIn(seconds: 45), .repsIn(seconds: 60)])
        #expect(records[2].lines.map(\.setIndex) == [0, 2])
        #expect(records[2].setIndices == [0, 2])
    }

    @Test func aTieIsNoRecord() {
        let records = PersonalBests.records(of: [[PlannedSet(reps: 25, seconds: 60)], [PlannedSet(reps: 25, seconds: 60)]])
        #expect(records[1].isEmpty)
    }

    @Test func zeroRepsAndZeroWeight() {
        #expect(RecordMetric.values(of: PlannedSet(reps: 0, seconds: 60)).isEmpty)
        #expect(RecordMetric.values(of: PlannedSet(reps: 0, seconds: 60, weightKg: 16)).isEmpty)
        #expect(RecordMetric.values(of: PlannedSet(reps: 20, seconds: 60, weightKg: 0)) == [.repsIn(seconds: 60): 20])
        let stats = ExerciseStats(sessions: [.init(date: Self.day, sets: [PlannedSet(reps: 0, seconds: 60)])])
        #expect(stats.points(.maxReps, seconds: 60).isEmpty)
        #expect(stats.times().first?.best.set == nil)
    }

    @Test func splitSideWithoutAValueStaysInItsTime() {
        // The right side lost its time, or has no reps: still reps at 60 s, never max time or max reps.
        let noTime = PlannedSet(reps: 20, seconds: 60, right: .init(reps: 24, seconds: nil))
        #expect(RecordMetric.values(of: noTime) == [.repsIn(seconds: 60): 24])
        let noReps = PlannedSet(reps: 20, seconds: 60, right: .init(reps: nil, seconds: 60))
        #expect(RecordMetric.values(of: noReps) == [.repsIn(seconds: 60): 20])
        let weighted = PlannedSet(reps: 20, seconds: 60, weightKg: 16, right: .init(reps: 18, seconds: 60, weightKg: 20))
        #expect(RecordMetric.values(of: weighted) == [.setVolumeIn(seconds: 60): 360])
    }

    @Test func withAndWithoutWeightAtOneTime() {
        let records = PersonalBests.records(of: [
            [PlannedSet(reps: 30, seconds: 60), PlannedSet(reps: 25, seconds: 60, weightKg: 16)],
            // More reps without the kettlebell, a heavier set with it.
            [PlannedSet(reps: 32, seconds: 60), PlannedSet(reps: 22, seconds: 60, weightKg: 20)],
        ])
        #expect(Set(records[1].lines.map(\.metric)) == [.repsIn(seconds: 60), .setVolumeIn(seconds: 60), .volume])
        let stats = ExerciseStats(sessions: [
            .init(date: Self.day, sets: [PlannedSet(reps: 30, seconds: 60), PlannedSet(reps: 25, seconds: 60, weightKg: 16)]),
        ])
        // The tile and chart of a weighted time show the set's volume.
        #expect(stats.times()[0].isVolume)
        #expect(stats.times()[0].best.value == 400)
        #expect(stats.points(.bestSetVolume, seconds: 60).map(\.value) == [400])
        #expect(stats.points(.maxReps, seconds: 60).map(\.value) == [30])
    }

    @Test func workoutVolumeAddsEveryTime() {
        let records = PersonalBests.records(of: [
            [PlannedSet(reps: 25, seconds: 60, weightKg: 16)],
            // Less per set, more in all: only the workout's volume.
            [PlannedSet(reps: 15, seconds: 30, weightKg: 16), PlannedSet(reps: 12, seconds: 30, weightKg: 16)],
        ])
        #expect(records[1].lines.map(\.metric) == [.volume])
        #expect(records[1].lines[0].volumeKg == 432)
    }

    @Test func manyTimesStayApart() {
        let seconds = [10, 15, 20, 30, 40, 45, 60, 75, 90, 120]
        let sessions = seconds.enumerated().map { index, time in
            ExerciseStats.Session(date: Self.day.addingTimeInterval(Double(index) * 86_400),
                                  sets: Array(repeating: PlannedSet(reps: 10 + index, seconds: time), count: index % 3 + 1))
        } + [ExerciseStats.Session(date: Self.day.addingTimeInterval(20 * 86_400), sets: [PlannedSet(reps: 5, seconds: 15)])]
        let stats = ExerciseStats(sessions: sessions)
        // 15 s twice; the rest once, latest first.
        #expect(stats.times().map(\.seconds) == [15, 120, 90, 75, 60, 45, 40, 30, 20, 10])
        #expect(stats.times().first?.best.value == 11)
        // Each time is its own line.
        for time in seconds {
            #expect(stats.points(.maxReps, seconds: time).count == (time == 15 ? 2 : 1))
        }
        #expect(stats.times(since: Self.day.addingTimeInterval(30 * 86_400)).isEmpty)
    }

    @Test func extremeTimes() {
        var bests = PersonalBests(workouts: [[PlannedSet(reps: 1, seconds: 1)], [PlannedSet(reps: 999, seconds: 3599)]])
        #expect(bests.add(PlannedSet(reps: 2, seconds: 1)) == [.repsIn(seconds: 1)])
        #expect(bests.add(PlannedSet(reps: 999, seconds: 3599)).isEmpty)
        // Ranks keep their order on the summary: reps first, weighted after, each by time.
        #expect(RecordMetric.repsIn(seconds: 3599).rank < RecordMetric.setVolumeIn(seconds: 1).rank)
        #expect(RecordMetric.volume.rank < RecordMetric.repsIn(seconds: 1).rank)
    }

    @Test func templateFromAWorkoutPlansTheTime() {
        // Mixed times saved from a workout: the card shows the time range.
        let summary = SetsSummary([PlannedSet(reps: 25, seconds: 45), PlannedSet(reps: 22, seconds: 60), PlannedSet(seconds: 30)])
        #expect(summary.value == .seconds(30...60))
    }
}
