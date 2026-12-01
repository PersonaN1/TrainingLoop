import SwiftData
import SwiftUI
import TrainingLoopCore

/// Top of Workouts (DESIGN V16): this week with a dot per day, swiped by weeks, and the sessions of the
/// selected day (today at first) with ▶. Planning itself is in the Calendar tab.
struct WeekPlanSection: View {
    @Environment(AppRouter.self) private var router
    @Query private var sessions: [Session]
    @Query(filter: #Predicate<Workout> { !$0.isActive }) private var workouts: [Workout]
    @Query private var templates: [Template]
    @State private var selected = CalendarDay(.now, calendar: .current)
    @State private var weekOffset = 0
    @Binding var startRequest: Session?
    private let calendar = Calendar.current

    var body: some View {
        let snapshot = ScheduleSnapshot(sessions: sessions, workouts: workouts, templates: templates)
        let daySessions = snapshot.sessions(on: selected)
        Section {
            HStack(spacing: 0) {
                ForEach(Array(zip(WeekdaySymbols.short(calendar), weekDays(snapshot.today))), id: \.1) { symbol, day in
                    VStack(spacing: 2) {
                        Text(symbol)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        DayCell(day: day, isSelected: day == selected, isToday: day == snapshot.today,
                                mark: snapshot.mark(on: day)) { selected = day }
                    }
                }
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 30).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                moveWeek(by: value.translation.width < 0 ? 1 : -1, today: snapshot.today)
            })
            .accessibilityAction(named: "Next Week") { moveWeek(by: 1, today: snapshot.today) }
            .accessibilityAction(named: "Previous Week") { moveWeek(by: -1, today: snapshot.today) }
            ForEach(daySessions) { session in
                NavigationLink(value: CalendarRoute.session(session.persistentModelID)) {
                    SessionRow(session: session, snapshot: snapshot) { startRequest = session }
                }
            }
        } header: {
            HStack {
                Text(CalendarFormat.header(selected))
                Spacer()
                Button("Calendar") { router.show(selected) }
                    .font(.footnote)
                    .textCase(nil)
            }
        } footer: {
            if daySessions.isEmpty {
                Text(selected < snapshot.today ? "Nothing was planned." : "Nothing planned. Pick a template below or plan in the Calendar.")
            }
        }
    }

    /// The seven days of the shown week, from the locale's first weekday.
    private func weekDays(_ today: CalendarDay) -> [CalendarDay] {
        let date = calendar.date(byAdding: .weekOfYear, value: weekOffset, to: today.date(in: calendar)) ?? .now
        guard let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start else { return [] }
        let first = CalendarDay(start, calendar: calendar)
        return (0..<7).map { first.adding(days: $0, calendar: calendar) }
    }

    private func moveWeek(by weeks: Int, today: CalendarDay) {
        weekOffset += weeks
        // Back on this week, today; else the same weekday of the new week.
        selected = weekOffset == 0 ? today : selected.adding(days: weeks * 7, calendar: calendar)
    }
}
