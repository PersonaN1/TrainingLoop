import Foundation
import SwiftData
import TrainingLoopCore

/// A client's session (PLAN, decisions 31, 46): a day, an optional time, one of the client's templates or a
/// name of its own. Coach's own model: TrainingLoop's `Session` knows workouts and statuses of doing, Coach's
/// only the plan to send. A repeat makes separate sessions, no series. Defaults on every field, as CloudKit needs.
@Model
final class ClientSession {
    /// Goes into the shipment: a second shipment updates the session at the client (decision 8).
    var id: UUID = UUID()
    var clientID: UUID = UUID()
    /// `CalendarDay.key`, yyyymmdd.
    var dayKey: Int = 0
    var minuteOfDay: Int?
    /// The name without a template; with one, the template's name when it was chosen, kept if it is deleted.
    var name: String = ""
    var templateID: UUID?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now
    /// When it was last sent, or marked sent by hand (decision 36); nil while not sent.
    var sentAt: Date?
    /// `CoachShipment.fingerprint` of what was sent: the session with its template. Another one now means "changed".
    var sentFingerprint: String?

    init(clientID: UUID, day: CalendarDay, minuteOfDay: Int? = nil, name: String, templateID: UUID? = nil) {
        self.clientID = clientID
        self.dayKey = day.key
        self.minuteOfDay = minuteOfDay
        self.name = name
        self.templateID = templateID
    }

    var day: CalendarDay {
        get { CalendarDay(key: dayKey) }
        set { dayKey = newValue.key }
    }
}

/// Where a session stands with sending (decision 36).
enum SendStatus: Equatable {
    case notSent
    case sent(Date)
    /// Sent, then the session or its template changed; an edit that brings everything back clears it.
    case changed

    init(_ session: ClientSession, fingerprint: String?) {
        if let sentAt = session.sentAt {
            self = session.sentFingerprint == fingerprint ? .sent(sentAt) : .changed
        } else {
            self = .notSent
        }
    }

    /// Not sent, or changed since: what "All Unsent" picks.
    var needsSending: Bool { self == .notSent || self == .changed }
}

extension ClientSession {
    /// Marks the session sent now, as `fingerprint`; nil clears the mark.
    func markSent(_ fingerprint: String?) {
        sentAt = fingerprint == nil ? nil : .now
        sentFingerprint = fingerprint
    }
}

/// Order, weeks, the next session and their words, apart from the views so tests reach them.
enum ClientSchedule {
    /// By day; within a day sessions without a time first, then by time (as TrainingLoop's `Schedule.ordered`).
    static func ordered(_ sessions: [ClientSession]) -> [ClientSession] {
        sessions.sorted { a, b in
            if a.dayKey != b.dayKey { return a.dayKey < b.dayKey }
            switch (a.minuteOfDay, b.minuteOfDay) {
            case (nil, .some): return true
            case (.some, nil): return false
            case let (.some(x), .some(y)) where x != y: return x < y
            default: return a.createdAt < b.createdAt
            }
        }
    }

    /// The first session from `today` on (DESIGN V1): today keeps its sessions to the end of the day, past times included.
    static func next(_ sessions: [ClientSession], today: CalendarDay) -> ClientSession? {
        ordered(sessions.filter { $0.dayKey >= today.key }).first
    }

    /// The seven days of the week with `day`, from the locale's first weekday.
    static func week(of day: CalendarDay, calendar: Calendar = .current) -> [CalendarDay] {
        guard let start = calendar.dateInterval(of: .weekOfYear, for: day.date(in: calendar))?.start else { return [day] }
        let first = CalendarDay(start, calendar: calendar)
        return (0..<7).map { first.adding(days: $0, calendar: calendar) }
    }

    /// The days of a new session: the chosen one, or the days of the repeat.
    static func plannedDays(from start: CalendarDay, weekdays: Set<Int>, weeks: Int,
                            calendar: Calendar = .current) -> [CalendarDay] {
        weekdays.isEmpty ? [start]
            : Schedule.repeatDays(from: start, weekdays: weekdays, weeks: weeks, calendar: calendar)
    }

    /// Room for `count` more sessions of a client: the limit of TrainingLoop (SPEC D26) for each client.
    static func hasRoom(for count: Int, existing: Int) -> Bool {
        existing + count <= Schedule.maxSessions
    }
}

/// Words of dates and times for sessions.
enum SessionFormat {
    /// "Thu, 18 Dec".
    static func day(_ day: CalendarDay, calendar: Calendar = .current) -> String {
        day.date(in: calendar).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    /// "18:00".
    static func time(_ minuteOfDay: Int, calendar: Calendar = .current) -> String {
        date(ofMinute: minuteOfDay, calendar: calendar).formatted(date: .omitted, time: .shortened)
    }

    /// "15–21 Dec", the week in the card's header; one day alone is "Thu, 18 Dec".
    static func week(_ days: [CalendarDay], calendar: Calendar = .current) -> String {
        guard let first = days.min(), let last = days.max() else { return "" }
        if first == last { return day(first, calendar: calendar) }
        return (first.date(in: calendar)..<last.date(in: calendar))
            .formatted(.interval.day().month(.abbreviated))
    }

    /// "sent 12 Dec".
    static func sent(_ date: Date) -> String {
        String(localized: "sent \(date.formatted(.dateTime.day().month(.abbreviated)))")
    }

    /// "today", "tomorrow" or "Thu, 18 Dec", for the client row.
    static func relativeDay(_ day: CalendarDay, today: CalendarDay, calendar: Calendar = .current) -> String {
        if day == today { return String(localized: "today") }
        if day == today.adding(days: 1, calendar: calendar) { return String(localized: "tomorrow") }
        return self.day(day, calendar: calendar)
    }

    /// "Today", "Tomorrow" or "Thu, 18 Dec", the sections of "By Next Session".
    static func sectionTitle(_ day: CalendarDay, today: CalendarDay, calendar: Calendar = .current) -> String {
        if day == today { return String(localized: "Today") }
        if day == today.adding(days: 1, calendar: calendar) { return String(localized: "Tomorrow") }
        return self.day(day, calendar: calendar).capitalizedFirst
    }

    /// A time of day as a date today, for time pickers.
    static func date(ofMinute minute: Int, calendar: Calendar = .current) -> Date {
        let midnight = calendar.startOfDay(for: .now)
        return calendar.date(byAdding: .minute, value: minute, to: midnight) ?? midnight
    }

    static func minute(of date: Date, calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}

extension ModelContext {
    /// A client's sessions in order.
    func sessions(of clientID: UUID) -> [ClientSession] {
        let descriptor = FetchDescriptor<ClientSession>(predicate: #Predicate { $0.clientID == clientID })
        return ClientSchedule.ordered((try? fetch(descriptor)) ?? [])
    }
}
