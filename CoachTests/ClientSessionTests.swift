import Foundation
import SwiftData
import Testing
import TrainingLoopCore
@testable import Coach

@MainActor
struct ClientSessionTests {
    /// Held for the test's life: `mainContext` doesn't keep its container.
    let container: ModelContainer
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.timeZone = TimeZone(identifier: "Europe/Moscow")!
        return calendar
    }()
    /// Wednesday.
    private let today = CalendarDay(year: 2026, month: 12, day: 16)

    init() throws {
        container = try ModelContainer(
            for: Schema(versionedSchema: CoachSchemaV1.self),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    private var context: ModelContext { container.mainContext }

    private func session(_ day: Int, _ minute: Int? = nil, name: String = "S", client: UUID = UUID(),
                         template: UUID? = nil, created: TimeInterval = 0) -> ClientSession {
        let session = ClientSession(clientID: client, day: CalendarDay(year: 2026, month: 12, day: day),
                                    minuteOfDay: minute, name: name, templateID: template)
        session.createdAt = Date(timeIntervalSince1970: created)
        return session
    }

    @Test func orderIsByDayThenWithoutTimeThenByTime() {
        let late = session(17, 19 * 60, name: "late")
        let early = session(17, 8 * 60, name: "early")
        let untimed = session(17, name: "untimed", created: 5)
        let before = session(16, 20 * 60, name: "before")
        let ordered = ClientSchedule.ordered([late, early, untimed, before]).map(\.name)
        #expect(ordered == ["before", "untimed", "early", "late"])
    }

    @Test func nextKeepsTodayToTheEndOfTheDay() {
        let yesterday = session(15, 10 * 60, name: "yesterday")
        let thisMorning = session(16, 1, name: "this morning")
        let friday = session(18, name: "friday")
        #expect(ClientSchedule.next([friday, yesterday, thisMorning], today: today)?.name == "this morning")
        #expect(ClientSchedule.next([yesterday], today: today) == nil)
    }

    @Test func weekStartsOnTheLocalesFirstDay() {
        let week = ClientSchedule.week(of: today, calendar: calendar)
        #expect(week.first == CalendarDay(year: 2026, month: 12, day: 14))
        #expect(week.last == CalendarDay(year: 2026, month: 12, day: 20))
        #expect(week.count == 7)
    }

    @Test func repeatMakesSeparateDays() {
        // Monday and Thursday (Calendar: 2 and 5) for two weeks from Wednesday.
        let days = ClientSchedule.plannedDays(from: today, weekdays: [2, 5], weeks: 2, calendar: calendar)
        #expect(days.map(\.day) == [17, 21, 24, 28])
        #expect(ClientSchedule.plannedDays(from: today, weekdays: [], weeks: 4, calendar: calendar) == [today])
        #expect(ClientSchedule.hasRoom(for: 2, existing: Schedule.maxSessions - 2))
        #expect(!ClientSchedule.hasRoom(for: 3, existing: Schedule.maxSessions - 2))
    }

    @Test func sectionsGoByDayThenTimeThenName() {
        let anna = Client(name: "Anna"), boris = Client(name: "Boris"), vera = Client(name: "Vera"),
            gleb = Client(name: "Gleb")
        let friday = CalendarDay(year: 2026, month: 12, day: 18)
        let next: [UUID: NextSession] = [
            anna.id: NextSession(day: friday, minuteOfDay: 18 * 60, title: "Legs"),
            boris.id: NextSession(day: today, minuteOfDay: nil, title: "Upper"),
            vera.id: NextSession(day: friday, minuteOfDay: 9 * 60, title: "Full"),
        ]
        let sections = ClientsByDay.sections([anna, boris, gleb, vera], next: next)
        #expect(sections.map(\.day) == [today, friday, nil])
        #expect(sections.map { $0.clients.map(\.name) } == [["Boris"], ["Vera", "Anna"], ["Gleb"]])
    }

    @Test func rowTextShowsDayOnlyWithoutASection() {
        let next = NextSession(day: today, minuteOfDay: nil, title: "Upper")
        #expect(next.text(showsDay: false, today: today) == "Upper")
        #expect(next.text(showsDay: true, today: today).hasSuffix(" · Upper"))
    }

    @Test func deletingAClientDeletesTheirSessions() throws {
        let anna = Client(name: "Anna"), boris = Client(name: "Boris")
        context.insert(anna)
        context.insert(boris)
        context.insert(session(17, client: anna.id))
        context.insert(session(18, client: anna.id))
        context.insert(session(18, client: boris.id))
        try context.save()
        context.deleteClient(anna)
        #expect(context.sessions(of: anna.id).isEmpty)
        #expect(context.sessions(of: boris.id).count == 1)
    }

    @Test func deletingATemplateKeepsItsSessionsUnderItsName() throws {
        let anna = Client(name: "Anna")
        context.insert(anna)
        let template = Template(name: "Legs", definition: TemplateDefinition(), sortIndex: 0)
        context.insert(template)
        context.put(template, in: .client(anna.id))
        // The session was made when the template had another name.
        context.insert(session(17, name: "Old", client: anna.id, template: template.id))
        template.name = "Legs"
        try context.save()
        context.deleteTemplate(template)
        let kept = try #require(context.sessions(of: anna.id).first)
        #expect(kept.templateID == nil)
        #expect(kept.name == "Legs")
    }

    /// The date picker stops where a link stops: a day outside `ShipmentCodec.years` would make the link unreadable.
    @Test func sessionDatesStayWithinWhatALinkCarries() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Moscow")!
        let range = ClientSessionView.sendableDates(calendar)
        #expect(CalendarDay(range.lowerBound, calendar: calendar) == CalendarDay(year: 2000, month: 1, day: 1))
        #expect(CalendarDay(range.upperBound, calendar: calendar) == CalendarDay(year: 2100, month: 12, day: 31))
    }
}
