import Foundation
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
}
