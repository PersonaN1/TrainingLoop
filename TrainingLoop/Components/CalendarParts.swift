import SwiftData
import SwiftUI
import TipKit
import TrainingLoopCore

// Pieces shared by the Calendar tab, the week on Workouts and the History record (SPEC D26, DESIGN V16).

extension Color {
    /// Amber: moved, or a day done in part.
    static let planPartial = dynamic(light: 0xC98000, dark: 0xFFB340)
    /// Muted red: missed. Not coral, which means a record (V7).
    static let planMissed = dynamic(light: 0xC9544B, dark: 0xEC786F)
    /// Green as rest, a little lighter in the dark for text.
    static let planDone = dynamic(light: 0x1E8E52, dark: 0x34C26E)

    private static func dynamic(light: Int, dark: Int) -> Color {
        func color(_ hex: Int) -> UIColor {
            UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? color(dark) : color(light) })
    }
}

/// Sessions and finished workouts with the statuses computed from them (SPEC D26). Built from all
/// sessions (at most 1000) and all finished workouts, as History does.
struct ScheduleSnapshot {
    let today: CalendarDay
    let calendar: Calendar
    private let sessionsByDay: [CalendarDay: [Session]]
    private let workoutsByDay: [CalendarDay: [Workout]]
    /// Days of the workouts counted for each session, by session ID.
    private let linkedDays: [UUID: [CalendarDay]]
    private let sessionIDs: Set<UUID>
    private let templates: [UUID: Template]

    init(sessions: [Session], workouts: [Workout], templates: [Template], today: CalendarDay? = nil,
         calendar: Calendar = .current) {
        self.calendar = calendar
        self.today = today ?? CalendarDay(.now, calendar: calendar)
        sessionsByDay = Dictionary(grouping: sessions.filter { !$0.isDeleted }, by: \.day)
        let finished = workouts.filter { !$0.isDeleted && !$0.isActive }
        workoutsByDay = Dictionary(grouping: finished) { CalendarDay($0.startedAt, calendar: calendar) }
        var linked: [UUID: [CalendarDay]] = [:]
        for workout in finished {
            guard let id = workout.sessionID else { continue }
            linked[id, default: []].append(CalendarDay(workout.startedAt, calendar: calendar))
        }
        linkedDays = linked
        sessionIDs = Set(sessions.map(\.id))
        self.templates = Dictionary(templates.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func scheduled(_ session: Session) -> ScheduledSession {
        session.scheduled(workoutDays: linkedDays[session.id] ?? [])
    }

    func status(of session: Session) -> SessionStatus { scheduled(session).status(today: today) }

    /// The day of the workout that counts, for "moved → Thu, 5 Dec".
    func workoutDay(of session: Session) -> CalendarDay? { linkedDays[session.id]?.min() }

    /// Sessions of the day in their order: no time first, then by time.
    func sessions(on day: CalendarDay) -> [Session] {
        let sessions = sessionsByDay[day] ?? []
        let byID = Dictionary(sessions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return Schedule.ordered(sessions.map(scheduled)).compactMap { byID[$0.id] }
    }

    /// Workouts of the day that don't count for one of its sessions: free ones and ones moved here.
    func otherWorkouts(on day: CalendarDay) -> [Workout] {
        let own = Set((sessionsByDay[day] ?? []).map(\.id))
        return (workoutsByDay[day] ?? [])
            .filter { $0.sessionID.map { !own.contains($0) } ?? true }
            .sorted { $0.startedAt < $1.startedAt }
    }

    /// The session a workout counts for, when it still exists.
    func countsForExistingSession(_ workout: Workout) -> Bool {
        workout.sessionID.map(sessionIDs.contains) ?? false
    }

    func mark(on day: CalendarDay) -> DayMark? {
        Schedule.mark(of: (sessionsByDay[day] ?? []).map(scheduled),
                      hasWorkout: !(workoutsByDay[day] ?? []).isEmpty, today: today)
    }

    func template(of session: Session) -> Template? { session.templateID.flatMap { templates[$0] } }

    /// The template's current name; the session's own without one (SPEC D26).
    func title(of session: Session) -> String { template(of: session)?.name ?? session.name }
}

enum CalendarFormat {
    /// "Fri, 11 Dec".
    static func day(_ day: CalendarDay, calendar: Calendar = .current) -> String {
        day.date(in: calendar).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    /// Non-breaking spaces, so "Fri, 4 Dec" never wraps in the middle of a sentence.
    static func unbroken(_ text: String) -> String {
        text.replacingOccurrences(of: " ", with: "\u{00A0}")
    }

    /// "18:00".
    static func time(_ minuteOfDay: Int, calendar: Calendar = .current) -> String {
        let midnight = calendar.startOfDay(for: .now)
        let date = calendar.date(byAdding: .minute, value: minuteOfDay, to: midnight) ?? midnight
        return date.formatted(date: .omitted, time: .shortened)
    }

    /// "Wednesday, 14 October", as History's day headers; "Today" for today.
    static func header(_ day: CalendarDay, calendar: Calendar = .current) -> String {
        HistoryFormat.day(day.date(in: calendar), calendar: calendar)
    }

    /// "December 2026", "Декабрь 2026" (the standalone name, without "г.").
    static func month(_ day: CalendarDay, calendar: Calendar = .current) -> String {
        let names = calendar.standaloneMonthSymbols
        guard names.indices.contains(day.month - 1) else { return "" }
        return "\(names[day.month - 1].capitalizedFirst) \(day.year)"
    }

    /// Status words under a session: "conducted", "moved → Thu, 5 Dec", "missed"; nil when planned.
    static func status(_ status: SessionStatus, workoutDay: CalendarDay?) -> String? {
        switch status {
        case .planned: nil
        case .conducted: String(localized: "conducted")
        case .missed: String(localized: "missed")
        case .moved:
            if let workoutDay { String(localized: "moved → \(day(workoutDay))") } else { String(localized: "moved") }
        }
    }
}

extension SessionStatus {
    var color: Color {
        switch self {
        case .planned: .accentColor
        case .conducted: .planDone
        case .moved: .planPartial
        case .missed: .planMissed
        }
    }
}

/// The one dot of a day (DESIGN V16): a ring while something is planned, else green, amber or red.
struct DayDot: View {
    let mark: DayMark?
    var size: CGFloat = 6

    var body: some View {
        Group {
            switch mark {
            case .planned: Circle().strokeBorder(Color.accentColor, lineWidth: 1.5)
            case .done: Circle().fill(Color.planDone)
            case .partial: Circle().fill(Color.planPartial)
            case .missed: Circle().fill(Color.planMissed)
            case nil: Color.clear
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

extension DayMark? {
    /// Spoken with the day number.
    var accessibilityText: String? {
        switch self {
        case .planned: String(localized: "planned")
        case .done: String(localized: "done")
        case .partial: String(localized: "done in part")
        case .missed: String(localized: "missed")
        case nil: nil
        }
    }
}

/// Ring, ✓, → or ✕ at the start of a session row.
struct SessionStatusIcon: View {
    let status: SessionStatus

    var body: some View {
        Group {
            switch status {
            case .planned: Image(systemName: "circle")
            case .conducted: Image(systemName: "checkmark.circle.fill")
            case .moved: Image(systemName: "arrow.right.circle.fill")
            case .missed: Image(systemName: "xmark.circle.fill")
            }
        }
        .font(.title3)
        .foregroundStyle(status.color)
        .accessibilityHidden(true)
    }
}

/// A session in a day list: status, name, "from Coach · 18:00 · no template · status", ▶ while not done.
struct SessionRow: View {
    let session: Session
    let snapshot: ScheduleSnapshot
    let start: () -> Void

    var body: some View {
        let status = snapshot.status(of: session)
        HStack(spacing: 12) {
            SessionStatusIcon(status: status)
            VStack(alignment: .leading, spacing: 2) {
                Text(snapshot.title(of: session))
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                let details = subtitle(status)
                if !details.isEmpty {
                    Text(details)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if !status.isDone {
                Button(action: start) {
                    Image(systemName: "play.fill")
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Color.accentColor, in: .circle)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Start")
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func subtitle(_ status: SessionStatus) -> String {
        var parts: [String] = []
        if let coach = session.coachName, !coach.isEmpty { parts.append(String(localized: "from \(coach)")) }
        if let minute = session.minuteOfDay { parts.append(CalendarFormat.time(minute)) }
        if session.templateID == nil {
            parts.append(String(localized: "no template"))
        } else if snapshot.template(of: session) == nil {
            parts.append(String(localized: "template deleted"))
        }
        if let text = CalendarFormat.status(status, workoutDay: snapshot.workoutDay(of: session)) {
            parts.append(text)
        }
        return parts.joined(separator: " · ")
    }
}

/// A workout of the day that isn't one of its sessions: a gray clock, "Workout without a session · 24 min".
struct DayWorkoutRow: View {
    let workout: Workout
    let snapshot: ScheduleSnapshot

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "clock.fill")
                .font(.title3)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                let kind = snapshot.countsForExistingSession(workout)
                    ? String(localized: "Moved session") : String(localized: "Workout without a session")
                Text("\(kind) · \(HistoryFormat.duration(workout.durationSeconds))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Start" from a list or a session screen: on another day it first asks to move the session (SPEC D26).
extension View {
    func sessionStart(_ request: Binding<Session?>) -> some View {
        modifier(SessionStartModifier(request: request))
    }
}

private struct SessionStartModifier: ViewModifier {
    @Environment(\.modelContext) private var context
    @Environment(WorkoutController.self) private var workouts
    @Binding var request: Session?
    @State private var moving: Session?

    func body(content: Content) -> some View {
        content
            .onChange(of: request?.id) {
                guard let session = request else { return }
                request = nil
                if session.day == CalendarDay(.now, calendar: .current) || workouts.workout != nil {
                    // A running workout just opens: it isn't replaced.
                    workouts.start(session, context: context)
                } else {
                    moving = session
                }
            }
            .alert("Move to today?",
                   isPresented: Binding(get: { moving != nil }, set: { if !$0 { moving = nil } }),
                   presenting: moving) { session in
                Button("Cancel", role: .cancel) {}
                Button("Start") {
                    // The workout opens full screen, which can't happen while the alert is still closing.
                    Task {
                        try? await Task.sleep(for: .milliseconds(400))
                        workouts.start(session, context: context)
                    }
                }
            } message: { session in
                Text("Session “\(title(of: session))” is on \(CalendarFormat.unbroken(CalendarFormat.day(session.day))). If you start it now, it will be moved to today.")
            }
    }

    private func title(of session: Session) -> String {
        guard let id = session.templateID,
              let template = try? context.fetch(FetchDescriptor<Template>(predicate: #Predicate { $0.id == id })).first
        else { return session.name }
        return template.name
    }
}

/// Lets the History record open a day in the Calendar tab.
@Observable
final class AppRouter {
    enum Tab: Hashable { case workouts, calendar, history, exercises, settings }

    var tab = Tab.workouts
    /// Set to show a day in the Calendar; the Calendar takes it and clears it.
    var calendarDay: CalendarDay?

    func show(_ day: CalendarDay) {
        calendarDay = day
        tab = .calendar
    }
}

/// First visit to the Calendar: what the dots mean (D25).
struct CalendarLegendTip: Tip {
    var id: String { TipsSetup.id("calendarLegend") }
    var title: Text { Text("Dots show how a day went") }
    var message: Text? { Text("ⓘ explains the colors.") }
    var image: Image? { Image(systemName: "calendar") }
}
