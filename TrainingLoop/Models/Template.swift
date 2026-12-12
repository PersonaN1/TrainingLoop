import Foundation
import SwiftData
import TrainingLoopCore

/// A template: list fields + the whole structure as one JSON value (TECH T2, ADR 0001).
@Model
final class Template {
    var id: UUID = UUID()
    var name: String = ""
    var sortIndex: Int = 0
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now
    /// Cache for the template card (DESIGN V5).
    var lastPerformedAt: Date?
    var definitionData: Data = Data()
    /// Key in `ExampleTemplates` of the example it was created as (SPEC D18); nil for the user's own
    /// templates and for copies. Finds the examples each device creates on its first launch (TECH T13).
    var exampleKey: String?
    /// Coach who sent it (SPEC D29); nil for the user's own templates. `id` is then the coach's template ID, so a
    /// second shipment of it finds it.
    var coachName: String?
    /// The coach's own ID (`ci`); nil for links made without it.
    var coachID: UUID?
    /// `ShipmentImport.Received` as JSON: the template as it came, to tell the user's edits from the coach's.
    var receivedData: Data?

    init(name: String, definition: TemplateDefinition, sortIndex: Int) {
        self.name = name
        self.sortIndex = sortIndex
        self.definition = definition
    }

    var definition: TemplateDefinition {
        get {
            do {
                return try JSONDecoder().decode(TemplateDefinition.self, from: definitionData)
            } catch {
                // Logged only: a damaged template shows up empty instead of stopping the app.
                Persistence.logger.error("Template definition can't be decoded: \(String(describing: error), privacy: .public)")
                return TemplateDefinition()
            }
        }
        set {
            definitionData = (try? JSONEncoder().encode(newValue)) ?? Data()
            updatedAt = .now
        }
    }

    var received: ShipmentImport.Received? {
        get { receivedData.flatMap { try? JSONDecoder().decode(ShipmentImport.Received.self, from: $0) } }
        set { receivedData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }
}
