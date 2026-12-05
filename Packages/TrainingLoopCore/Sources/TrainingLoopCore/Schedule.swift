import Foundation

/// A calendar date without a time or time zone: the day a session is planned for (SPEC D26). Sessions keep
/// their day when the user travels, unlike a `Date` at midnight.
public struct CalendarDay: Hashable, Comparable, Codable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// Stored form: `yyyymmdd`, ordered like the days themselves, so a month is one range query.
    public init(key: Int) {
        self.init(year: key / 10_000, month: key / 100 % 100, day: key % 100)
    }

    public var key: Int { year * 10_000 + month * 100 + day }

    /// Start of the day in `calendar`'s time zone.
    public func date(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    public func adding(days: Int, calendar: Calendar) -> CalendarDay {
        CalendarDay(calendar.date(byAdding: .day, value: days, to: date(in: calendar)) ?? date(in: calendar),
                    calendar: calendar)
    }

    public static func < (lhs: CalendarDay, rhs: CalendarDay) -> Bool { lhs.key < rhs.key }
}

/// Where a session stands; computed, never stored (SPEC D26).
public enum SessionStatus: Hashable, Sendable {
    /// Today or later, no workout yet.
    case planned
    /// A workout started from it was saved on its day.
    case conducted
    /// A workout started from it was saved on another day, earlier or later.
    case moved
    /// Its day has passed without a workout.
    case missed

    public var isDone: Bool { self == .conducted || self == .moved }
}

/// The one dot of a day in the calendar (DESIGN V16).
public enum DayMark: Hashable, Sendable {
    /// Green: every session conducted, or a workout on a day without sessions.
    case done
    /// Amber: some sessions conducted and some not, or a session moved.
    case partial
    /// Red: the day has passed and none of its sessions was done.
    case missed
    /// Teal ring: sessions still ahead.
    case planned
}

/// The fields of a session the schedule rules need.
public struct ScheduledSession: Hashable, Sendable {
    public var id: UUID
    public var day: CalendarDay
    /// Minutes since midnight; nil when no time is set.
    public var minuteOfDay: Int?
    public var templateID: UUID?
    public var createdAt: Date
    /// Days of the saved workouts started from it (or linked to it later).
    public var workoutDays: [CalendarDay]

    public init(id: UUID = UUID(), day: CalendarDay, minuteOfDay: Int? = nil, templateID: UUID? = nil,
                createdAt: Date = .now, workoutDays: [CalendarDay] = []) {
        self.id = id
        self.day = day
        self.minuteOfDay = minuteOfDay
        self.templateID = templateID
        self.createdAt = createdAt
        self.workoutDays = workoutDays
    }

    /// Counted by the earliest workout, so a second one on another device changes nothing.
    public func status(today: CalendarDay) -> SessionStatus {
        if let first = workoutDays.min() { return first == day ? .conducted : .moved }
        return day < today ? .missed : .planned
    }
}

/// Rules of the calendar (SPEC D26, DESIGN V16).
public enum Schedule {
    /// Order within a day: sessions without a time first, in the order they were added; then by time.
    public static func ordered(_ sessions: [ScheduledSession]) -> [ScheduledSession] {
        sessions.sorted { a, b in
            switch (a.minuteOfDay, b.minuteOfDay) {
            case (nil, .some): return true
            case (.some, nil): return false
            case let (.some(x), .some(y)) where x != y: return x < y
            default: return a.createdAt < b.createdAt
            }
        }
    }

    /// The dot of one day. `hasWorkout`: any workout was saved that day, whether or not it counts for a
    /// session. Amber and red only appear once nothing is planned: today keeps its ring until the end.
    public static func mark(of sessions: [ScheduledSession], hasWorkout: Bool, today: CalendarDay) -> DayMark? {
        guard !sessions.isEmpty else { return hasWorkout ? .done : nil }
        let statuses = sessions.map { $0.status(today: today) }
        if statuses.contains(.planned) { return .planned }
        if statuses.allSatisfy({ $0 == .conducted }) { return .done }
        // Trained, but not what was planned (or forgot to start from the calendar): not a plain miss.
        if !statuses.contains(where: \.isDone) { return hasWorkout ? .partial : .missed }
        return .partial
    }

    /// The session a template started outside the calendar counts for: today's first open session with
    /// the same template, matched by ID (SPEC D26).
    public static func session(forTemplate templateID: UUID, among sessions: [ScheduledSession],
                               today: CalendarDay) -> ScheduledSession? {
        ordered(sessions.filter { $0.day == today && $0.templateID == templateID && $0.workoutDays.isEmpty }).first
    }

    /// Sessions a saved workout can be linked to by hand: not yet done, within a week of the workout.
    public static func linkCandidates(for workoutDay: CalendarDay, among sessions: [ScheduledSession],
                                      calendar: Calendar) -> [ScheduledSession] {
        let from = workoutDay.adding(days: -7, calendar: calendar)
        let to = workoutDay.adding(days: 7, calendar: calendar)
        let open = sessions.filter { $0.workoutDays.isEmpty && $0.day >= from && $0.day <= to }
        return Dictionary(grouping: open, by: \.day).sorted { $0.key < $1.key }.flatMap { ordered($0.value) }
    }

    public static let maxRepeatWeeks = 12

    /// Repeat without a series: the days from `start` over `weeks` weeks that fall on `weekdays`
    /// (1 = Sunday … 7 = Saturday, as in `Calendar`). Each becomes a separate session.
    public static func repeatDays(from start: CalendarDay, weekdays: Set<Int>, weeks: Int,
                                  calendar: Calendar) -> [CalendarDay] {
        let count = min(max(weeks, 1), maxRepeatWeeks) * 7
        return (0..<count).compactMap { offset in
            let day = start.adding(days: offset, calendar: calendar)
            return weekdays.contains(calendar.component(.weekday, from: day.date(in: calendar))) ? day : nil
        }
    }

    /// Limit like the template limit of D8.
    public static let maxSessions = 1000
}
