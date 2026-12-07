#if canImport(ActivityKit) && os(iOS)
import ActivityKit
import Foundation

/// Live Activity / Dynamic Island data (TECH T8, DESIGN V11): the rest card or the set card.
/// Texts come localized from the app; the countdown runs in the system.
public struct WorkoutActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public struct Rest: Codable, Hashable, Sendable {
            public var start: Date
            public var end: Date
            /// Time left while paused; then `start` and `end` aren't counted down.
            public var pausedLeft: TimeInterval?

            public init(start: Date, end: Date, pausedLeft: TimeInterval?) {
                self.start = start
                self.end = end
                self.pausedLeft = pausedLeft
            }
        }

        /// The set timer (SPEC D27): counts down to `end`; a set on time counts on past it.
        public struct Work: Codable, Hashable, Sendable {
            public var start: Date
            public var end: Date
            /// A set on time: past zero it counts up until "Stop".
            public var countsOn: Bool
            /// Reps in a set time at zero or stopped: the reps are typed in the app.
            public var isStopped: Bool

            public init(start: Date, end: Date, countsOn: Bool, isStopped: Bool) {
                self.start = start
                self.end = end
                self.countsOn = countsOn
                self.isStopped = isStopped
            }
        }

        /// The rest in progress; nil shows the set card.
        public var rest: Rest?
        /// The set timer in progress; optional, so an activity of an earlier build still reads.
        public var work: Work?
        /// The next set has a set timer: "Start" instead of "Done".
        public var canStartTimer: Bool?
        /// The next set's exercise; nil when every set is ticked.
        public var exerciseName: String?
        public var setNumber: Int
        public var setCount: Int
        /// "62.5 kg × 8", "× 12", "45 s"; empty when nothing is planned.
        public var plan: String
        /// "Superset · next Pull-ups".
        public var supersetNext: String?
        /// The next set has values to tick with "Done" (D7).
        public var canComplete: Bool

        public var isResting: Bool { rest != nil }

        public init(rest: Rest?, work: Work? = nil, exerciseName: String?, setNumber: Int, setCount: Int, plan: String,
                    supersetNext: String?, canComplete: Bool, canStartTimer: Bool = false) {
            self.rest = rest
            self.work = work
            self.canStartTimer = canStartTimer
            self.exerciseName = exerciseName
            self.setNumber = setNumber
            self.setCount = setCount
            self.plan = plan
            self.supersetNext = supersetNext
            self.canComplete = canComplete
        }
    }

    public var workoutName: String
    public var startedAt: Date
    /// The app's interface language ("en", "ru"): the widget extension only knows the system one (SPEC D28).
    /// Optional, so an activity started by an older build still decodes.
    public var language: String?

    public init(workoutName: String, startedAt: Date, language: String? = nil) {
        self.workoutName = workoutName
        self.startedAt = startedAt
        self.language = language
    }
}
#endif
