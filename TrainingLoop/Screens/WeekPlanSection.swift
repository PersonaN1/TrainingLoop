import SwiftData
import SwiftUI
import TrainingLoopCore

/// Top of Workouts (DESIGN V16): this week with a dot per day, swiped by weeks. Only the dots: a tap on
/// a day opens it in the Calendar tab, where its sessions and workouts are.
struct WeekPlanSection: View {
    @Environment(AppRouter.self) private var router
    @Query private var sessions: [Session]
    @Query(filter: #Predicate<Workout> { !$0.isActive }) private var workouts: [Workout]
    @Query private var templates: [Template]
    @State private var weekOffset = 0
    private let calendar = Calendar.current

    var body: some View {
        let snapshot = ScheduleSnapshot(sessions: sessions, workouts: workouts, templates: templates)
        let days = weekDays(snapshot.today)
        Section {
            HStack(spacing: 0) {
                ForEach(Array(zip(WeekdaySymbols.short(calendar), days)), id: \.1) { symbol, day in
                    VStack(spacing: 2) {
                        Text(symbol)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        DayCell(day: day, isSelected: false, isToday: day == snapshot.today,
                                mark: snapshot.mark(on: day)) { router.show(day) }
                    }
                }
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 30).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                weekOffset += value.translation.width < 0 ? 1 : -1
            })
            .accessibilityAction(named: "Next Week") { weekOffset += 1 }
            .accessibilityAction(named: "Previous Week") { weekOffset -= 1 }
        } header: {
            HStack {
                // The month most of the week is in.
                Text(CalendarFormat.month(days.count == 7 ? days[3] : snapshot.today))
                Spacer()
                Button("Calendar") { router.show(weekOffset == 0 ? snapshot.today : days.first ?? snapshot.today) }
                    .font(.footnote)
                    .textCase(nil)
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
}
