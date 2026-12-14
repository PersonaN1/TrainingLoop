import Foundation
import SwiftData
import TrainingLoopCore

/// Takes a coach's shipment into the store (SPEC D29, TECH T15). The rules are `ShipmentImport` in TrainingLoopCore;
/// this describes the store to it and carries out its operations.
@MainActor
enum ShipmentReceiver {
    static func plan(_ shipment: Shipment, context: ModelContext) -> ShipmentImport.Plan {
        ShipmentImport.plan(shipment, store: store(context))
    }

    static func store(_ context: ModelContext) -> ShipmentImport.Store {
        let exercises = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let templates = (try? context.fetch(FetchDescriptor<Template>())) ?? []
        let sessions = (try? context.fetch(FetchDescriptor<Session>())) ?? []
        let saved = (try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { !$0.isActive && $0.sessionID != nil }))) ?? []
        let done = Set(saved.compactMap(\.sessionID))
        return ShipmentImport.Store(
            exercises: exercises.map { exercise in
                ShipmentImport.StoredExercise(id: exercise.id, builtinKey: exercise.builtinKey, names: exercise.allNames,
                                              measure: exercise.measure, weighted: exercise.weighted,
                                              bySide: exercise.bySide, isHidden: exercise.isHidden,
                                              isArchived: exercise.isArchived)
            },
            templates: templates.map { template in
                ShipmentImport.StoredTemplate(id: template.id, name: template.name, definition: template.definition,
                                              received: template.received)
            },
            sessions: sessions.map { session in
                ShipmentImport.StoredSession(id: session.id, day: session.day, minuteOfDay: session.minuteOfDay,
                                             templateID: session.templateID, name: session.name,
                                             coachName: session.coachName, coachID: session.coachID,
                                             isDone: done.contains(session.id))
            })
    }

    /// `choices` for the templates the user edited after they came; the coach's version replaces them by default.
    static func accept(_ plan: ShipmentImport.Plan, choices: [UUID: ShipmentImport.Choice] = [:], context: ModelContext) {
        let exercises = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        func exercise(_ id: UUID) -> Exercise? { exercises.first { $0.id == id } }
        func template(_ id: UUID) -> Template? {
            (try? context.fetch(FetchDescriptor<Template>(predicate: #Predicate { $0.id == id })))?.first
        }
        func session(_ id: UUID) -> Session? {
            (try? context.fetch(FetchDescriptor<Session>(predicate: #Predicate { $0.id == id })))?.first
        }
        var last = FetchDescriptor<Template>(sortBy: [SortDescriptor(\.sortIndex, order: .reverse)])
        last.fetchLimit = 1
        var nextSortIndex = ((try? context.fetch(last))?.first?.sortIndex ?? -1) + 1

        for operation in plan.operations(choices: choices) {
            switch operation {
            case .createBuiltinExercise(let builtin):
                context.insert(Exercise(builtin: builtin))
            case .createExercise(let id, let sent):
                let added = Exercise(name: sent.name, measure: sent.measure, weighted: sent.weighted,
                                     primaryGroup: sent.primaryGroup, equipment: sent.equipment)
                added.id = id
                added.muscles = sent.muscles
                added.bySide = sent.bySide
                context.insert(added)
            case .showExercise(let id):
                exercise(id)?.isHidden = false
            case .restoreExercise(let id):
                exercise(id)?.isArchived = false
            case .detachTemplate(let id, let newID):
                guard let mine = template(id) else { continue }
                mine.id = newID
                mine.coachName = nil
                mine.coachID = nil
                mine.received = nil
                mine.updatedAt = .now
            case .createTemplate(let id, let name, let definition, let received):
                let added = Template(name: name, definition: definition, sortIndex: nextSortIndex)
                nextSortIndex += 1
                added.id = id
                added.coachName = plan.coachName
                added.coachID = plan.coachID
                added.received = received
                context.insert(added)
            case .replaceTemplate(let id, let name, let definition, let received):
                guard let stored = template(id) else { continue }
                stored.name = name
                stored.definition = definition
                stored.coachName = plan.coachName
                stored.coachID = plan.coachID
                stored.received = received
            case .createSession(let planned):
                let added = Session(day: planned.day, minuteOfDay: planned.minuteOfDay, name: planned.name,
                                    templateID: planned.templateID, coachName: plan.coachName)
                added.id = planned.id
                added.coachID = plan.coachID
                context.insert(added)
            case .updateSession(let planned):
                session(planned.id)?.edit { stored in
                    stored.dayKey = planned.day.key
                    stored.minuteOfDay = planned.minuteOfDay
                    stored.name = planned.name
                    stored.templateID = planned.templateID
                    stored.coachName = plan.coachName
                    stored.coachID = plan.coachID
                }
            }
        }
        context.saveOrReport()
    }
}
