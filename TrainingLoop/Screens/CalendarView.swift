import SwiftData
import SwiftUI
import TipKit
import TrainingLoopCore

/// The Calendar tab: the month with one dot per day, the selected day's sessions and workouts below
/// (SPEC D26, DESIGN V16).
struct CalendarView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Query private var sessions: [Session]
    @Query(filter: #Predicate<Workout> { !$0.isActive }) private var workouts: [Workout]
    @Query private var templates: [Template]

    @State private var month = CalendarView.firstOfMonth(CalendarDay(.now, calendar: .current))
    @State private var selected = CalendarDay(.now, calendar: .current)
    @State private var path: [CalendarRoute] = []
    @State private var adding = false
    @State private var showsLegend = false
    @State private var startRequest: Session?
    private let legendTip = CalendarLegendTip()
    private let calendar = Calendar.current

    var body: some View {
        let snapshot = ScheduleSnapshot(sessions: sessions, workouts: workouts, templates: templates)
        NavigationStack(path: $path) {
            List {
                Section {
                    monthHeader
                    MonthGrid(month: month, selected: $selected, snapshot: snapshot)
                        .gesture(DragGesture(minimumDistance: 30).onEnded { value in
                            guard abs(value.translation.width) > abs(value.translation.height) else { return }
                            changeMonth(by: value.translation.width < 0 ? 1 : -1)
                        })
                }
                .listRowSeparator(.hidden)
                Section {
                    TipView(legendTip).tipRow()
                }
                daySection(snapshot)
            }
            // A large title and buttons on the right, as on the other tabs.
            .navigationTitle("Calendar")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Today") { show(CalendarDay(.now, calendar: calendar)) }
                        .disabled(selected == snapshot.today && month == Self.firstOfMonth(snapshot.today))
                }
                // iOS 26+ merges neighbouring items into one glass capsule; keep "+" on its own.
                if #available(iOS 26, *) {
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New Session", systemImage: "plus") { adding = true }
                }
            }
            .navigationDestination(for: CalendarRoute.self) { route in
                destination(route)
            }
            .sheet(isPresented: $adding) {
                SessionEditorView(day: selected)
            }
            .sheet(isPresented: $showsLegend) {
                CalendarLegendView()
                    .presentationDetents([.medium])
            }
            .sessionStart($startRequest)
            .onChange(of: router.calendarDay, initial: true) { _, day in
                guard let day else { return }
                router.calendarDay = nil
                path = []
                show(day)
            }
        }
    }

    private var monthHeader: some View {
        HStack {
            Button("Previous Month", systemImage: "chevron.left") { changeMonth(by: -1) }
                .labelStyle(.iconOnly)
            Spacer()
            HStack(spacing: 6) {
                Text(CalendarFormat.month(month))
                    .font(.headline)
                Button("What the Dots Mean", systemImage: "info.circle") {
                    legendTip.invalidate(reason: .actionPerformed)
                    showsLegend = true
                }
                .labelStyle(.iconOnly)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Next Month", systemImage: "chevron.right") { changeMonth(by: 1) }
                .labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
        .fontWeight(.semibold)
    }

    @ViewBuilder
    private func daySection(_ snapshot: ScheduleSnapshot) -> some View {
        let daySessions = snapshot.sessions(on: selected)
        let dayWorkouts = snapshot.otherWorkouts(on: selected)
        Section {
            ForEach(daySessions) { session in
                NavigationLink(value: CalendarRoute.session(session.persistentModelID)) {
                    SessionRow(session: session, snapshot: snapshot) { startRequest = session }
                }
            }
            ForEach(dayWorkouts) { workout in
                NavigationLink(value: CalendarRoute.workout(workout.persistentModelID)) {
                    DayWorkoutRow(workout: workout, snapshot: snapshot)
                }
            }
            if daySessions.isEmpty && dayWorkouts.isEmpty {
                Text(selected < snapshot.today ? "No workouts this day." : "Nothing planned.")
                    .foregroundStyle(.secondary)
            }
            Button("Add Session", systemImage: "plus") { adding = true }
        } header: {
            Text(CalendarFormat.header(selected))
        }
    }

    @ViewBuilder
    private func destination(_ route: CalendarRoute) -> some View {
        switch route {
        case .session(let id):
            if let session = context.model(for: id) as? Session, !session.isDeleted {
                SessionView(session: session)
            }
        case .workout(let id):
            if let workout = context.model(for: id) as? Workout, !workout.isDeleted {
                WorkoutRecordView(workout: workout) {
                    path.removeAll { $0 == route }
                    context.deleteWorkouts([workout])
                }
            }
        }
    }

    private func show(_ day: CalendarDay) {
        selected = day
        month = Self.firstOfMonth(day)
    }

    private func changeMonth(by months: Int) {
        let date = calendar.date(byAdding: .month, value: months, to: month.date(in: calendar)) ?? .now
        month = CalendarDay(date, calendar: calendar)
        // The selection follows: today in the current month, else the 1st.
        let today = CalendarDay(.now, calendar: calendar)
        selected = Self.firstOfMonth(today) == month ? today : month
    }

    static func firstOfMonth(_ day: CalendarDay) -> CalendarDay {
        CalendarDay(year: day.year, month: day.month, day: 1)
    }
}

enum CalendarRoute: Hashable {
    case session(PersistentIdentifier)
    case workout(PersistentIdentifier)
}

/// Weeks of a month, a dot under each day; the selected day filled, today in the accent (DESIGN V9, V16).
private struct MonthGrid: View {
    let month: CalendarDay
    @Binding var selected: CalendarDay
    let snapshot: ScheduleSnapshot

    var body: some View {
        let calendar = snapshot.calendar
        let days = cells(calendar)
        // A plain Grid, not LazyVGrid: a lazy grid in a List row loops UICollectionView's self-sizing
        // on iOS 18 and crashes the app the first time the Calendar tab shows.
        Grid(horizontalSpacing: 2, verticalSpacing: 4) {
            GridRow {
                ForEach(Array(WeekdaySymbols.short(calendar).enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            ForEach(Array(stride(from: 0, to: days.count, by: 7)), id: \.self) { start in
                GridRow {
                    ForEach(start..<start + 7, id: \.self) { index in
                        if index < days.count, let day = days[index] {
                            DayCell(day: day, isSelected: day == selected, isToday: day == snapshot.today,
                                    mark: snapshot.mark(on: day)) { selected = day }
                        } else {
                            Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                        }
                    }
                }
            }
        }
    }

    /// nil cells before the 1st, then every day of the month.
    private func cells(_ calendar: Calendar) -> [CalendarDay?] {
        let start = month.date(in: calendar)
        guard let count = calendar.range(of: .day, in: .month, for: start)?.count else { return [] }
        let weekday = calendar.component(.weekday, from: start)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: leading)
            + (0..<count).map { CalendarDay(year: month.year, month: month.month, day: $0 + 1) }
    }
}

/// A day number with its dot below; used by the month and by the week on Workouts.
struct DayCell: View {
    let day: CalendarDay
    let isSelected: Bool
    let isToday: Bool
    let mark: DayMark?
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(spacing: 3) {
                Text(day.day.formatted())
                    .font(.callout.weight(isToday || isSelected ? .semibold : .regular))
                    .monospacedDigit()
                    // On the primary-colored circle the number takes the background color, so it
                    // stays readable in dark mode too.
                    .foregroundStyle(isSelected ? (isToday ? Color.white : Color(.systemBackground))
                                     : isToday ? Color.accentColor : Color.primary)
                    .frame(width: 32, height: 32)
                    .background {
                        if isSelected { Circle().fill(isToday ? Color.accentColor : Color.primary.opacity(0.75)) }
                    }
                DayDot(mark: mark)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var accessibilityLabel: String {
        let date = day.date(in: .current).formatted(date: .complete, time: .omitted)
        guard let mark = mark.accessibilityText else { return date }
        return "\(date), \(mark)"
    }
}

enum WeekdaySymbols {
    /// "Mo Tu …", starting on the locale's first day of the week.
    static func short(_ calendar: Calendar) -> [String] {
        let symbols = calendar.shortStandaloneWeekdaySymbols
        guard symbols.count == 7 else { return [] }
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first]).map(\.capitalizedFirst)
    }
}

/// ⓘ next to the month: what each dot means (DESIGN V16).
struct CalendarLegendView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                row(.done, "All sessions done, or a workout on a day without sessions.")
                row(.partial, "Done in part, or a session was moved.")
                row(.missed, "The day passed and no session was done.")
                row(.planned, "Sessions ahead. Today keeps the ring until the day ends.")
            }
            .navigationTitle("Dots in the Calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
    }

    private func row(_ mark: DayMark, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 14) {
            DayDot(mark: mark, size: 12)
            Text(text)
        }
    }
}

extension ModelContext {
    /// Deleting a session leaves its workouts as they are: they just lose the "Session" line (SPEC D26).
    func deleteSessions(_ sessions: [Session]) {
        for session in sessions { delete(session) }
        saveOrReport()
    }
}
