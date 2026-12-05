import Foundation

/// An exercise's statistics from its history: chart points, record tiles, best weight for reps
/// (SPEC D10, DESIGN V7).
public struct ExerciseStats: Sendable {
    /// One workout's sets of the exercise, in the order they were done.
    public struct Session: Sendable {
        public var date: Date
        public var sets: [PlannedSet]

        public init(date: Date, sets: [PlannedSet]) {
            self.date = date
            self.sets = sets
        }
    }

    /// What the chart shows: one value per workout.
    public enum Metric: Hashable, CaseIterable, Sendable {
        /// The heaviest real set.
        case bestWeight
        /// Weight × reps of all sets.
        case volume
        case maxReps
        case totalReps
        case maxSeconds
        /// Reps in a set time with weight (D27): the most weight × reps of one set, its better side.
        case bestSetVolume

        /// The chart's choices: weight first (V7); no 1RM chart. Reps in a set time chart one time at
        /// a time (`points(_:seconds:)`), the set's volume first when weighted (D27).
        public static func available(measure: Measure, weighted: Bool) -> [Metric] {
            switch measure {
            case .time: [.maxSeconds]
            case .reps: weighted ? [.bestWeight, .volume] : [.maxReps, .totalReps]
            case .repsAndTime: weighted ? [.bestSetVolume, .maxReps] : [.maxReps]
            }
        }

        /// The better side counts for a best, both sides for a total (D23).
        func value(of sets: [PlannedSet]) -> Double? {
            let sides = sets.flatMap(\.sides)
            let value: Double? = switch self {
            case .bestWeight: sides.compactMap(\.weightKg).max()
            case .volume: PersonalBests.volume(of: sets)
            case .maxReps: sides.compactMap(\.reps).max().map(Double.init)
            case .totalReps: Double(sides.compactMap(\.reps).reduce(0, +))
            case .maxSeconds: sides.compactMap(\.seconds).max().map(Double.init)
            case .bestSetVolume: sides.map { WorkoutVolume.of(weightKg: $0.weightKg, reps: $0.reps) }.max()
            }
            guard let value, value > 0 else { return nil }
            return value
        }
    }

    public struct Point: Equatable, Sendable {
        /// Index into `sessions`.
        public var session: Int
        public var date: Date
        public var value: Double
        /// The all-time best of this metric (coral with 🏆): one point, the earliest of equal ones.
        /// Records broken along the way stay in History.
        public var isRecord: Bool
    }

    /// A best value and where it came from.
    public struct Highlight: Equatable, Sendable {
        public var value: Double
        /// The set behind it; nil for a workout's volume.
        public var set: PlannedSet?
        public var date: Date
    }

    /// Oldest first.
    public let sessions: [Session]
    /// Each session's records, as in History (🏆).
    public let records: [ExerciseWorkoutRecords]

    public init(sessions: [Session]) {
        self.sessions = sessions.sorted { $0.date < $1.date }
        records = PersonalBests.records(of: self.sessions.map(\.sets))
    }

    public var workoutCount: Int { sessions.count }

    /// Some set was done with weight; without it a weighted exercise charts reps (push-ups with
    /// optional added weight).
    public var hasWeight: Bool {
        sessions.contains { $0.sets.flatMap(\.sides).contains { ($0.weightKg ?? 0) > 0 } }
    }

    /// One point per workout that has a value, oldest first; the peak is the record.
    /// `seconds` keeps only the sets of that time (reps in a set time, D27).
    public func points(_ metric: Metric, seconds: Int? = nil) -> [Point] {
        var points = sessions.indices.compactMap { index in
            metric.value(of: sets(of: sessions[index], seconds: seconds)).map {
                Point(session: index, date: sessions[index].date, value: $0, isRecord: false)
            }
        }
        var peak: Int?
        for index in points.indices where points[index].value > (peak.map { points[$0].value } ?? 0) + 1e-6 {
            peak = index
        }
        if let peak { points[peak].isRecord = true }
        return points
    }

    /// The heaviest real set; of equal weights the one with more reps, then the earliest.
    public var bestWeight: Highlight? {
        best { set in set.weightKg.flatMap { $0 > 0 ? $0 + Double(set.reps ?? 0) / 10_000 : nil } }
            .map { Highlight(value: $0.set?.weightKg ?? 0, set: $0.set, date: $0.date) }
    }

    /// The highest Epley estimate (`OneRepMax`): a reference value, never a record. Reps in a set time
    /// aren't estimated (D27).
    public var estimatedMax: Highlight? {
        best(of: { !$0.isRepsInTime }) { set in
            set.weightKg.flatMap { weight in set.reps.flatMap { OneRepMax.estimate(weightKg: weight, reps: $0) } }
        }
    }

    public var maxReps: Highlight? {
        best { set in set.reps.flatMap { $0 > 0 ? Double($0) : nil } }
    }

    public var maxSeconds: Highlight? {
        best { set in set.seconds.flatMap { $0 > 0 ? Double($0) : nil } }
    }

    /// The most volume in one workout.
    public var bestVolume: Highlight? {
        var result: Highlight?
        for session in sessions {
            let volume = PersonalBests.volume(of: session.sets)
            if volume > (result?.value ?? 0) + 1e-6 { result = Highlight(value: volume, set: nil, date: session.date) }
        }
        return result
    }

    /// The heaviest real set with at least this many reps, for each of `RecordMetric.repTargets`
    /// that has one.
    public var bestWeightForReps: [(reps: Int, best: Highlight)] {
        RecordMetric.repTargets.compactMap { target in
            best { set in
                guard let weight = set.weightKg, weight > 0, let reps = set.reps, reps >= target else { return nil }
                return weight
            }
            .map { (target, $0) }
        }
    }

    private func sets(of session: Session, seconds: Int?) -> [PlannedSet] {
        guard let seconds else { return session.sets }
        return session.sets.filter { $0.seconds == seconds }
    }

    /// One time of reps in a set time (D27): how often it was done and its best set.
    public struct TimeBest: Equatable, Sendable {
        public var seconds: Int
        public var workoutCount: Int
        public var lastDate: Date
        /// Reps, or weight × reps when some set of this time had weight; `set` is its better side.
        public var best: Highlight
        public var isVolume: Bool
    }

    /// Each set time of reps in a set time, most done first, of equals the latest (D27). `since` keeps the
    /// workouts from that date on, for the chart's period; records use all.
    public func times(since: Date? = nil) -> [TimeBest] {
        var result: [Int: TimeBest] = [:]
        for session in sessions where since.map({ session.date >= $0 }) ?? true {
            let bySeconds = Dictionary(grouping: session.sets.filter(\.isRepsInTime)) { $0.seconds ?? 0 }
            for (seconds, sets) in bySeconds {
                var entry = result[seconds] ?? TimeBest(seconds: seconds, workoutCount: 0, lastDate: session.date,
                                                        best: Highlight(value: 0, set: nil, date: session.date),
                                                        isVolume: false)
                entry.workoutCount += 1
                entry.lastDate = max(entry.lastDate, session.date)
                for side in sets.flatMap(\.sides) {
                    let volume = WorkoutVolume.of(weightKg: side.weightKg, reps: side.reps)
                    if volume > 0, !entry.isVolume {
                        entry.isVolume = true
                        entry.best = Highlight(value: 0, set: nil, date: session.date)
                    }
                    let value = entry.isVolume ? volume : Double(side.reps ?? 0)
                    if value > entry.best.value { entry.best = Highlight(value: value, set: side, date: session.date) }
                }
                result[seconds] = entry
            }
        }
        return result.values.sorted {
            ($0.workoutCount, $0.lastDate, -$0.seconds) > ($1.workoutCount, $1.lastDate, -$1.seconds)
        }
    }

    /// The set side with the highest score; the earliest wins a tie. `sets` picks whole sets: a side of a
    /// split set alone may miss a value its set has.
    private func best(of sets: (PlannedSet) -> Bool = { _ in true }, _ score: (PlannedSet) -> Double?) -> Highlight? {
        var result: Highlight?
        for session in sessions {
            for set in session.sets.filter(sets).flatMap(\.sides) {
                guard let value = score(set), value > (result?.value ?? -.infinity) else { continue }
                result = Highlight(value: value, set: set, date: session.date)
            }
        }
        return result
    }
}
