#if DEBUG
import Foundation
import SwiftData
import TrainingLoopCore

/// Debug builds only: sessions around today in every state, for working on the Calendar and for
/// screenshots. Launch with `-SampleSchedule YES` (after `-SampleHistory YES`); does nothing once
/// there are sessions.
enum SampleSchedule {
    @MainActor
    static func insertIfRequested(_ context: ModelContext) {
        guard UserDefaults.standard.bool(forKey: "SampleSchedule"), context.sessionCount() == 0,
              let templates = try? context.fetch(FetchDescriptor<Template>(sortBy: [SortDescriptor(\.sortIndex)])),
              !templates.isEmpty
        else { return }
        let calendar = Calendar.current
        let today = CalendarDay(.now, calendar: calendar)
        let workouts = (try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { !$0.isActive }))) ?? []
        let byDay = Dictionary(grouping: workouts) { CalendarDay($0.startedAt, calendar: calendar) }

        func add(_ offset: Int, _ template: Template?, name: String = "", minute: Int? = nil,
                 coach: String? = nil) -> Session {
            let session = Session(day: today.adding(days: offset, calendar: calendar), minuteOfDay: minute,
                                  name: template?.name ?? name, templateID: template?.id, coachName: coach)
            context.insert(session)
            return session
        }
        // The past three weeks: workouts count for their sessions; a gap is a missed session.
        for offset in -21 ... -1 {
            let day = today.adding(days: offset, calendar: calendar)
            let template = templates[(offset + 21) % templates.count]
            if let workout = byDay[day]?.first {
                // Every fourth one was started on its own, so it shows as a workout without a session.
                if (offset + 21) % 4 != 0 {
                    workout.sessionID = add(offset, template, coach: offset < -10 ? "Anna" : nil).id
                }
            } else if offset % 7 == 0 {
                _ = add(offset, template)
            }
        }
        // Moved: planned for yesterday, done the day before.
        if let earlier = byDay[today.adding(days: -2, calendar: calendar)]?.first, earlier.sessionID == nil {
            earlier.sessionID = add(-1, templates[0]).id
        }
        // Today: one done later, one with a time, one without a template.
        _ = add(0, templates[0], coach: "Anna")
        _ = add(0, templates.count > 1 ? templates[1] : templates[0], minute: 18 * 60 + 30)
        // Ahead: two weeks of Mon / Wed / Fri.
        let weekdays: Set<Int> = [2, 4, 6]
        for day in Schedule.repeatDays(from: today.adding(days: 1, calendar: calendar), weekdays: weekdays,
                                       weeks: 2, calendar: calendar) {
            let index = Int(day.key) % templates.count
            let session = Session(day: day, name: templates[index].name, templateID: templates[index].id,
                                  coachName: "Anna")
            context.insert(session)
        }
        _ = add(3, nil, name: "Swimming", minute: 7 * 60)
        context.saveOrReport()
    }
}
#endif
