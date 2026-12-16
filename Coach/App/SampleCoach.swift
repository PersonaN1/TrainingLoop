#if DEBUG
import Foundation
import SwiftData
import TrainingLoopCore

/// Debug builds only: a coach's week for the App Store screenshots and the site (docs/coach/APPSTORE.md).
/// Launch with `-SampleCoach YES`: three Library templates, six clients with their templates and sessions around
/// today — some sent, one changed after sending — the coach's name, and Clients sorted by the next session.
/// Russian names when the first preferred language is Russian. Does nothing once there are clients.
@MainActor
enum SampleCoach {
    static func insertIfRequested(_ context: ModelContext, signature: CoachSignature) {
        guard UserDefaults.standard.bool(forKey: "SampleCoach"),
              ((try? context.fetchCount(FetchDescriptor<Client>())) ?? 0) == 0
        else { return }
        let ru = Locale.preferredLanguages.first?.hasPrefix("ru") == true
        signature.rename(ru ? "Алексей" : "Alex")
        UserDefaults.standard.set(ClientsSort.nextSession.rawValue, forKey: "clientsSort")

        let library = libraryTemplates(ru: ru).enumerated().map { index, item in
            let template = Template(name: item.name, definition: item.definition, sortIndex: index)
            context.insert(template)
            return template
        }
        context.saveOrReport()

        let calendar = Calendar.current
        let today = CalendarDay(.now, calendar: calendar)
        let exercises = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let lookup = ExerciseLookup(exercises)

        for (index, sample) in clients(ru: ru).enumerated() {
            let client = Client(name: sample.name)
            client.telegram = sample.telegram
            client.phone = sample.phone
            client.note = sample.note
            client.createdAt = .now.addingTimeInterval(TimeInterval(-86_400 * (30 - index)))
            context.insert(client)
            let templates = sample.templates.compactMap { context.copy(library[$0], to: .client(client.id)) }
            for (number, plan) in sample.sessions.enumerated() {
                let template = templates[number % templates.count]
                let session = ClientSession(clientID: client.id, day: today.adding(days: plan.day, calendar: calendar),
                                            minuteOfDay: plan.minute, name: template.name, templateID: template.id)
                context.insert(session)
                switch plan.mark {
                case .none: break
                case .sent:
                    session.markSent(CoachShipment.fingerprint(of: session, template: template, exercise: { lookup[$0] }))
                    session.sentAt = .now.addingTimeInterval(-86_400 * 3)
                case .changed:
                    session.markSent("sent before the time moved")
                    session.sentAt = .now.addingTimeInterval(-86_400 * 3)
                }
            }
        }
        context.saveOrReport()
    }

    private enum Mark { case none, sent, changed }
    private struct Plan { var day: Int; var minute: Int?; var mark: Mark = .none }
    private struct Sample {
        var name: String, telegram: String, phone: String, note: String
        var templates: [Int]
        var sessions: [Plan]
    }

    private static func clients(ru: Bool) -> [Sample] {
        let names = ru
            ? ["Анна Смирнова", "Дмитрий Козлов", "Мария Иванова", "Олег Петров", "Екатерина Волкова", "Сергей Новиков"]
            : ["Anna Smith", "David Clark", "Maria Lopez", "Oliver Brown", "Kate Wilson", "Sam Taylor"]
        let notes = ru
            ? ["Колено после травмы — без глубоких приседов", "Готовится к полумарафону", "", "Утром, до работы", "", "Зал у дома"]
            : ["Knee after an injury — no deep squats", "Training for a half marathon", "", "Mornings, before work", "", "Gym near home"]
        let plans: [[Plan]] = [
            [Plan(day: -2, minute: 18 * 60, mark: .sent), Plan(day: 0, minute: 18 * 60, mark: .changed),
             Plan(day: 2, minute: 18 * 60, mark: .sent), Plan(day: 5, minute: 11 * 60), Plan(day: 7, minute: 18 * 60),
             Plan(day: 9, minute: 18 * 60)],
            [Plan(day: 0, minute: 9 * 60, mark: .sent), Plan(day: 3, minute: 9 * 60), Plan(day: 7, minute: 9 * 60)],
            [Plan(day: 1, minute: 7 * 60 + 30, mark: .sent), Plan(day: 4, minute: 7 * 60 + 30)],
            [Plan(day: 1, minute: 19 * 60), Plan(day: 3, minute: 19 * 60), Plan(day: 6, minute: nil)],
            [Plan(day: 2, minute: 12 * 60), Plan(day: 5, minute: 12 * 60)],
            [Plan(day: 4, minute: nil)],
        ]
        let telegrams = ["anna_fit", "dkozlov", "maria_run", "oleg_p", "kate_w", "sam_t"]
        let templates = [[0, 1], [1, 2], [2, 0], [0, 1], [1], [2]]
        return names.indices.map { index in
            Sample(name: names[index], telegram: telegrams[index], phone: "+7 900 123-45-\(String(format: "%02d", 10 + index))",
                   note: notes[index], templates: templates[index], sessions: plans[index])
        }
    }

    private static func libraryTemplates(ru: Bool) -> [(name: String, definition: TemplateDefinition)] {
        [
            (ru ? "Ноги и ягодицы" : "Legs and Glutes", TemplateDefinition(items: [
                .exercise(exercise("barbell_back_squat", sets: 4, reps: 8, kg: 60, rest: 120)),
                .exercise(exercise("romanian_deadlift", sets: 3, reps: 10, kg: 50, rest: 90)),
                .superset(TemplateSuperset(exercises: [
                    exercise("barbell_hip_thrust", sets: 3, reps: 12, kg: 70, rest: 60),
                    exercise("dumbbell_lunge", sets: 3, reps: 10, kg: 12, rest: 60),
                ], restWithinSeconds: 30, restAfterSeconds: 90)),
                .exercise(exercise("plank", sets: 3, seconds: 45, rest: 60)),
            ])),
            (ru ? "Верх тела" : "Upper Body", TemplateDefinition(items: [
                .exercise(exercise("barbell_bench_press", sets: 4, reps: 8, kg: 50, rest: 120)),
                .superset(TemplateSuperset(exercises: [
                    exercise("lat_pulldown", sets: 3, reps: 10, kg: 45, rest: 60),
                    exercise("overhead_press", sets: 3, reps: 10, kg: 30, rest: 60),
                ], restWithinSeconds: 30, restAfterSeconds: 90)),
                .exercise(exercise("seated_cable_row", sets: 3, reps: 12, kg: 40, rest: 90)),
            ])),
            (ru ? "Всё тело" : "Full Body", TemplateDefinition(items: [
                .exercise(exercise("leg_press", sets: 3, reps: 12, kg: 100, rest: 90)),
                .exercise(exercise("dumbbell_bench_press", sets: 3, reps: 10, kg: 16, rest: 90)),
                .exercise(exercise("barbell_row", sets: 3, reps: 10, kg: 40, rest: 90)),
                .exercise(exercise("plank", sets: 3, seconds: 45, rest: 60)),
            ])),
        ]
    }

    private static func exercise(_ key: String, sets: Int, reps: Int? = nil, seconds: Int? = nil, kg: Double? = nil,
                                 rest: Int) -> TemplateExercise {
        guard let builtin = BuiltinExercises.exercise(key: key) else { preconditionFailure("Unknown built-in exercise \(key)") }
        return TemplateExercise(exerciseID: builtin.exerciseID,
                                sets: Array(repeating: PlannedSet(reps: reps, seconds: seconds, weightKg: kg), count: sets),
                                restSeconds: rest)
    }
}
#endif
