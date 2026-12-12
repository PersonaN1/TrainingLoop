import Foundation
import SwiftUI
import SwiftData
import TrainingLoopCore

/// A planned workout on a date (SPEC D26): with a template or without one (a name, done as a free
/// workout). Its status is computed from the workouts started from it, never stored.
@Model
final class Session {
    var id: UUID = UUID()
    /// `CalendarDay.key` (yyyymmdd): the day stays the same in any time zone.
    var dayKey: Int = 0
    /// Minutes since midnight; nil when no time is set.
    var minuteOfDay: Int?
    /// Name for a session without a template; with one, the template's current name is shown. Kept
    /// when the template is deleted, so the session still reads "Legs".
    var name: String = ""
    /// The template it runs. Kept even when no template with this ID exists (deleted, or not synced
    /// yet): the session picks it up again when it comes back (SPEC D26, TECH T13).
    var templateID: UUID?
    /// Coach who sent it; nil for the user's own sessions.
    var coachName: String?
    /// The coach's own ID (`ci`, SPEC D29); nil for the user's sessions and for links made without it.
    var coachID: UUID?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(day: CalendarDay, minuteOfDay: Int? = nil, name: String, templateID: UUID? = nil,
         coachName: String? = nil) {
        self.dayKey = day.key
        self.minuteOfDay = minuteOfDay
        self.name = name
        self.templateID = templateID
        self.coachName = coachName
    }

    var day: CalendarDay {
        get { CalendarDay(key: dayKey) }
        set {
            dayKey = newValue.key
            updatedAt = .now
        }
    }

    /// Changes made by the user go through here, so the latest edit wins when copies merge (TECH T13).
    func edit(_ change: (Session) -> Void) {
        change(self)
        updatedAt = .now
    }

    /// Time of day for a picker: today at that minute.
    static func date(ofMinute minute: Int, calendar: Calendar = .current) -> Date {
        let midnight = calendar.startOfDay(for: .now)
        return calendar.date(byAdding: .minute, value: minute, to: midnight) ?? midnight
    }

    static func minute(of date: Date, calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// The facts the schedule rules need; `workoutDays` are the days of the saved workouts linked to it.
    func scheduled(workoutDays: [CalendarDay]) -> ScheduledSession {
        ScheduledSession(id: id, day: day, minuteOfDay: minuteOfDay, templateID: templateID,
                         createdAt: createdAt, workoutDays: workoutDays)
    }
}

extension ModelContext {
    /// Sessions of the days `from…to`, inclusive.
    func sessions(from: CalendarDay, to: CalendarDay) -> [Session] {
        let low = from.key, high = to.key
        let descriptor = FetchDescriptor<Session>(predicate: #Predicate { $0.dayKey >= low && $0.dayKey <= high })
        do {
            return try fetch(descriptor)
        } catch {
            Persistence.report("Fetching sessions failed", error)
            return []
        }
    }

    /// The session a template started outside the calendar counts for: today's first open one with
    /// the same template (SPEC D26).
    func openSession(forTemplate templateID: UUID, today: CalendarDay) -> Session? {
        let candidates = sessions(from: today, to: today).filter { $0.templateID == templateID }
        guard !candidates.isEmpty else { return nil }
        let done = Set(candidates.map(\.id).filter { id in
            let linked = FetchDescriptor<Workout>(predicate: #Predicate { $0.sessionID == id })
            return ((try? fetchCount(linked)) ?? 0) > 0
        })
        let scheduled = candidates.map { $0.scheduled(workoutDays: done.contains($0.id) ? [today] : []) }
        guard let match = Schedule.session(forTemplate: templateID, among: scheduled, today: today) else { return nil }
        return candidates.first { $0.id == match.id }
    }

    func sessionCount() -> Int {
        (try? fetchCount(FetchDescriptor<Session>())) ?? 0
    }

    /// Sessions that plan this template.
    func sessionCount(template id: UUID) -> Int {
        (try? fetchCount(FetchDescriptor<Session>(predicate: #Predicate { $0.templateID == id }))) ?? 0
    }

    /// Before a template is deleted: its sessions keep its name, and its ID to pick it up again (SPEC D26).
    func keepSessionNames(of template: Template) {
        let id = template.id
        let planned = (try? fetch(FetchDescriptor<Session>(predicate: #Predicate { $0.templateID == id }))) ?? []
        for session in planned where session.name != template.name {
            session.name = template.name
        }
    }

    /// Finished workouts of a day that count for no session, for "Count it?" on a past session.
    func unlinkedWorkouts(on day: CalendarDay, calendar: Calendar = .current) -> [Workout] {
        let start = day.date(in: calendar)
        let end = day.adding(days: 1, calendar: calendar).date(in: calendar)
        let descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { !$0.isActive && $0.startedAt >= start && $0.startedAt < end && $0.sessionID == nil },
            sortBy: [SortDescriptor(\.startedAt)])
        return (try? fetch(descriptor)) ?? []
    }
}

extension ModelContext {
    /// Under "Delete this template?": what happens to the sessions that plan it (SPEC D26).
    func templateDeleteMessage(_ template: Template) -> Text {
        let count = sessionCount(template: template.id)
        guard count > 0 else { return Text("Workouts in History stay.") }
        return Text("Workouts in History stay. The template is in \(count) sessions — they will stay without a template.")
    }
}
