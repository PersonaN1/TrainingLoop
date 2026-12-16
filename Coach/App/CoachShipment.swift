import Foundation
import TrainingLoopCore

/// What the Send screen sends (PLAN, decision 35; DESIGN V4): the coach's templates as a `Shipment`, the message
/// around its link, and the Telegram link that opens the client's chat with that message typed in.
enum CoachShipment {
    /// The shipment of these templates. Built-in exercises go by number; the coach's own are described in full,
    /// each once. An exercise that is no longer stored is left out (the editor shows it as "Unknown Exercise"):
    /// the client couldn't do it anyway.
    static func make(templates: [Template], exercise: (UUID) -> Exercise?, coachName: String, coachID: UUID?,
                     comment: String) -> Shipment {
        var customs: [Shipment.CustomExercise] = []
        var customIndex: [UUID: Int] = [:]

        func shipped(_ item: TemplateExercise) -> Shipment.Exercise? {
            guard let stored = exercise(item.exerciseID) else { return nil }
            let ref: Shipment.ExerciseRef
            if let builtin = stored.builtin {
                ref = .builtin(builtin.number)
            } else if let index = customIndex[stored.id] {
                ref = .custom(index)
            } else {
                customIndex[stored.id] = customs.count
                ref = .custom(customs.count)
                customs.append(Shipment.CustomExercise(
                    name: stored.name, measure: stored.measure, weighted: stored.weighted,
                    primaryGroup: stored.primaryGroup, muscles: stored.muscles, equipment: stored.equipment,
                    bySide: stored.bySide))
            }
            return Shipment.Exercise(ref: ref, sets: item.sets, restSeconds: item.restSeconds)
        }

        let shippedTemplates = templates.map { template in
            let items = template.definition.items.compactMap { item -> Shipment.Item? in
                switch item {
                case .exercise(let exercise):
                    return shipped(exercise).map(Shipment.Item.exercise)
                case .superset(let superset):
                    let exercises = superset.exercises.compactMap(shipped)
                    switch exercises.count {
                    case 0: return nil
                    case 1: return .exercise(exercises[0])
                    default:
                        return .superset(Shipment.Superset(exercises: exercises,
                                                           restWithinSeconds: superset.restWithinSeconds,
                                                           restAfterSeconds: superset.restAfterSeconds))
                    }
                }
            }
            return Shipment.Template(id: template.id, name: template.name, items: items)
        }

        let trimmedComment = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        return Shipment(coachName: coachName, coachID: coachID, comment: trimmedComment.isEmpty ? nil : trimmedComment,
                        customExercises: customs, templates: shippedTemplates)
    }

    /// The message the client gets: a line naming what came, then the link (DESIGN V4). Made here, not edited:
    /// after "Telegram" it sits in the input field, where the coach can add to it.
    static func message(templateNames: [String], link: String) -> String {
        let names = templateNames.map { "«\($0)»" }.formatted(.list(type: .and))
        let title = templateNames.count == 1
            ? String(localized: "Template \(names):")
            : String(localized: "Templates \(names):")
        return title + "\n" + link
    }

    /// `t.me/<username>?text=…`: Telegram opens the client's chat with the message in the input field.
    static func telegramURL(username: String, text: String) -> URL? {
        guard !username.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "t.me"
        components.path = "/" + username
        components.queryItems = [URLQueryItem(name: "text", value: text)]
        // `+` stays as is in a query; Telegram would read it as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url
    }
}
