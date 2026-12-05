import Foundation
import Testing
@testable import TrainingLoopCore

struct ScheduleTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }

    private func day(_ month: Int, _ day: Int) -> CalendarDay { CalendarDay(year: 2026, month: month, day: day) }

    // Thursday, 10 December 2026.
    private var today: CalendarDay { day(12, 10) }

    @Test func dayKeyRoundTripsAndOrders() {
        let thursday = day(12, 10)
        #expect(thursday.key == 20261210)
        #expect(CalendarDay(key: thursday.key) == thursday)
        #expect(day(11, 30) < day(12, 1))
        #expect(day(12, 31).adding(days: 1, calendar: calendar) == CalendarDay(year: 2027, month: 1, day: 1))
        #expect(CalendarDay(thursday.date(in: calendar), calendar: calendar) == thursday)
    }

    @Test func statusComesFromTheEarliestWorkout() {
        #expect(ScheduledSession(day: today).status(today: today) == .planned)
        #expect(ScheduledSession(day: day(12, 11)).status(today: today) == .planned)
        #expect(ScheduledSession(day: day(12, 9)).status(today: today) == .missed)
        #expect(ScheduledSession(day: day(12, 4), workoutDays: [day(12, 4)]).status(today: today) == .conducted)
        // Done the next day, or started from the future: moved.
        #expect(ScheduledSession(day: day(12, 4), workoutDays: [day(12, 5)]).status(today: today) == .moved)
        #expect(ScheduledSession(day: day(12, 11), workoutDays: [today]).status(today: today) == .moved)
        // Two workouts (two devices): the earliest decides.
        #expect(ScheduledSession(day: day(12, 4), workoutDays: [day(12, 6), day(12, 4)]).status(today: today)
                == .conducted)
    }

    @Test func untimedSessionsComeFirstInTheOrderAdded() {
        let base = Date(timeIntervalSince1970: 0)
        let evening = ScheduledSession(day: today, minuteOfDay: 18 * 60, createdAt: base)
        let morning = ScheduledSession(day: today, minuteOfDay: 7 * 60, createdAt: base.addingTimeInterval(3))
        let first = ScheduledSession(day: today, createdAt: base.addingTimeInterval(1))
        let second = ScheduledSession(day: today, createdAt: base.addingTimeInterval(2))
        #expect(Schedule.ordered([evening, second, morning, first]).map(\.id)
                == [first.id, second.id, morning.id, evening.id])
    }

    @Test func dayMarks() {
        let done = ScheduledSession(day: day(12, 7), workoutDays: [day(12, 7)])
        let missed = ScheduledSession(day: day(12, 7))
        let moved = ScheduledSession(day: day(12, 4), workoutDays: [day(12, 5)])
        #expect(Schedule.mark(of: [], hasWorkout: false, today: today) == nil)
        #expect(Schedule.mark(of: [], hasWorkout: true, today: today) == .done)
        #expect(Schedule.mark(of: [done], hasWorkout: true, today: today) == .done)
        #expect(Schedule.mark(of: [done, missed], hasWorkout: true, today: today) == .partial)
        #expect(Schedule.mark(of: [moved], hasWorkout: false, today: today) == .partial)
        #expect(Schedule.mark(of: [missed], hasWorkout: false, today: today) == .missed)
        // Trained without starting from the calendar: not a plain miss.
        #expect(Schedule.mark(of: [missed], hasWorkout: true, today: today) == .partial)
        // Today keeps its ring while anything is left, even after one session is done.
        let todayDone = ScheduledSession(day: today, workoutDays: [today])
        #expect(Schedule.mark(of: [todayDone, ScheduledSession(day: today)], hasWorkout: true, today: today)
                == .planned)
        #expect(Schedule.mark(of: [todayDone], hasWorkout: true, today: today) == .done)
    }

    @Test func templateStartCountsForTodaysFirstOpenSession() {
        let legs = UUID()
        let base = Date(timeIntervalSince1970: 0)
        let done = ScheduledSession(day: today, templateID: legs, createdAt: base, workoutDays: [today])
        let evening = ScheduledSession(day: today, minuteOfDay: 18 * 60, templateID: legs, createdAt: base)
        let morning = ScheduledSession(day: today, minuteOfDay: 9 * 60, templateID: legs, createdAt: base)
        let tomorrow = ScheduledSession(day: day(12, 11), templateID: legs)
        let other = ScheduledSession(day: today, templateID: UUID())
        let sessions = [done, evening, morning, tomorrow, other]
        #expect(Schedule.session(forTemplate: legs, among: sessions, today: today)?.id == morning.id)
        #expect(Schedule.session(forTemplate: UUID(), among: sessions, today: today) == nil)
    }

    @Test func linkCandidatesAreOpenSessionsWithinAWeek() {
        let open = ScheduledSession(day: day(12, 4))
        let done = ScheduledSession(day: day(12, 5), workoutDays: [day(12, 5)])
        let far = ScheduledSession(day: day(11, 20))
        let later = ScheduledSession(day: day(12, 12))
        let result = Schedule.linkCandidates(for: day(12, 5), among: [later, far, done, open], calendar: calendar)
        #expect(result.map(\.id) == [open.id, later.id])
    }

    @Test func repeatMakesSeparateDaysOnChosenWeekdays() {
        // Mondays and Thursdays from Monday, 14 December, for 4 weeks: 8 sessions up to 7 January.
        let days = Schedule.repeatDays(from: day(12, 14), weekdays: [2, 5], weeks: 4, calendar: calendar)
        #expect(days.count == 8)
        #expect(days.first == day(12, 14))
        #expect(days.last == CalendarDay(year: 2027, month: 1, day: 7))
        #expect(Schedule.repeatDays(from: day(12, 14), weekdays: [2], weeks: 50, calendar: calendar).count
                == Schedule.maxRepeatWeeks)
    }

    @Test func oldActiveWorkoutFilesStillDecode() throws {
        let workout = ActiveWorkout(name: "Legs", startedAt: Date(timeIntervalSince1970: 0))
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(workout)) as! [String: Any]
        json.removeValue(forKey: "sessionID")
        let decoded = try JSONDecoder().decode(ActiveWorkout.self,
                                               from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.sessionID == nil)
    }
}
