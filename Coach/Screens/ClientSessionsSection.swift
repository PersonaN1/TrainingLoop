import SwiftUI
import TrainingLoopCore

/// "Sessions · 15–21 Dec" in the client's card (DESIGN V3): the week strip ‹ Mo…Su › and the sessions of that week.
/// A tap on a day selects it; an empty selected day shows "+ Session on Thu, 18 Dec" in its place.
struct ClientSessionsSection: View {
    /// The client's sessions, in order.
    let sessions: [ClientSession]
    /// Names of the client's templates by ID: a session shows its template's current name.
    let templateNames: [UUID: String]
    @Binding var selectedDay: CalendarDay
    let today: CalendarDay
    let add: (CalendarDay) -> Void
    let open: (ClientSession) -> Void
    let delete: (ClientSession) -> Void
    private let calendar = Calendar.current

    var body: some View {
        let days = ClientSchedule.week(of: selectedDay, calendar: calendar)
        let byDay = Dictionary(grouping: sessions.filter { days.contains($0.day) }, by: \.dayKey)
        Section {
            WeekStrip(days: days, selectedDay: $selectedDay, today: today,
                      marked: Set(sessions.map(\.dayKey)))
            ForEach(days, id: \.self) { day in
                let daySessions = byDay[day.key] ?? []
                if daySessions.isEmpty, day == selectedDay {
                    Button { add(day) } label: {
                        Label("Session on \(SessionFormat.day(day))", systemImage: "plus")
                    }
                    .id(day.key)
                }
                ForEach(Array(daySessions.enumerated()), id: \.element.persistentModelID) { index, session in
                    Button { open(session) } label: {
                        ClientSessionRow(session: session, title: title(of: session), isPast: day < today)
                    }
                    .tint(.primary)
                    .id(index == 0 ? AnyHashable(day.key) : AnyHashable(session.persistentModelID))
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) { delete(session) }
                    }
                }
            }
        } header: {
            Text("Sessions · \(SessionFormat.week(days, calendar: calendar))")
        } footer: {
            if byDay.isEmpty {
                Text("No sessions this week.")
            }
        }
    }

    private func title(of session: ClientSession) -> String {
        session.templateID.flatMap { templateNames[$0] } ?? session.name
    }
}

/// ‹ Mo … Su ›: day numbers with a dot under days with sessions (gray in the past), the selected day filled.
private struct WeekStrip: View {
    let days: [CalendarDay]
    @Binding var selectedDay: CalendarDay
    let today: CalendarDay
    let marked: Set<Int>
    private let calendar = Calendar.current

    var body: some View {
        HStack(spacing: 0) {
            Button("Previous Week", systemImage: "chevron.left") { move(by: -7) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .frame(width: 28)
            ForEach(Array(zip(SessionWeekdays.short(calendar), days)), id: \.1) { symbol, day in
                VStack(spacing: 2) {
                    Text(symbol)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    StripDay(day: day, isSelected: day == selectedDay, isToday: day == today,
                             mark: marked.contains(day.key) ? (day < today ? .past : .ahead) : nil) {
                        selectedDay = day
                    }
                }
            }
            Button("Next Week", systemImage: "chevron.right") { move(by: 7) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .frame(width: 28)
        }
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 30).onEnded { value in
            guard abs(value.translation.width) > abs(value.translation.height) else { return }
            move(by: value.translation.width < 0 ? 7 : -7)
        })
        .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
    }

    /// The selection keeps its weekday (DESIGN V3).
    private func move(by days: Int) {
        selectedDay = selectedDay.adding(days: days, calendar: calendar)
    }
}

/// A day number with its dot, as TrainingLoop's `DayCell`; the selected day is filled with the sea color.
private struct StripDay: View {
    enum Mark { case ahead, past }

    let day: CalendarDay
    let isSelected: Bool
    let isToday: Bool
    let mark: Mark?
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(spacing: 3) {
                Text(day.day.formatted())
                    .font(.callout.weight(isToday || isSelected ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? Color.white : isToday ? Color.accentColor : Color.primary)
                    .frame(width: 32, height: 32)
                    .background {
                        if isSelected { Circle().fill(Color.accentColor) }
                    }
                Group {
                    switch mark {
                    case .ahead: Circle().strokeBorder(Color.accentColor, lineWidth: 1.5)
                    case .past: Circle().fill(Color.secondary.opacity(0.6))
                    case nil: Color.clear
                    }
                }
                .frame(width: 6, height: 6)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var accessibilityLabel: String {
        let date = day.date(in: .current).formatted(date: .complete, time: .omitted)
        return mark == nil ? date : "\(date), \(String(localized: "has sessions"))"
    }
}

/// A session in the card (DESIGN V3), as TrainingLoop's session row: the status ring, the name, "Thu, 18 Dec, 10:00".
/// Past sessions are muted. Statuses of sending come in step 5B.
struct ClientSessionRow: View {
    let session: ClientSession
    let title: String
    let isPast: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "circle")
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .opacity(isPast ? 0.55 : 1)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        var text = SessionFormat.day(session.day)
        if let minute = session.minuteOfDay { text += ", " + SessionFormat.time(minute) }
        if session.templateID == nil { text += " · " + String(localized: "no template") }
        return text
    }
}
