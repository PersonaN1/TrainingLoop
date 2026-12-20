import Foundation
import SwiftData
import TrainingLoopCore

/// Whose template it is (PLAN, decision 45): `Template` is TrainingLoop's and stays as it is, so the link is
/// Coach's own. A template without a link is a Library template.
@Model
final class ClientTemplate {
    var clientID: UUID = UUID()
    var templateID: UUID = UUID()

    init(clientID: UUID, templateID: UUID) {
        self.clientID = clientID
        self.templateID = templateID
    }
}

/// Where a template lives: the Library or one client's templates. Copies are independent (decision 34).
enum TemplatePlace: Equatable {
    case library
    case client(UUID)
}

extension ModelContext {
    private func allTemplates() -> [Template] {
        (try? fetch(FetchDescriptor<Template>(sortBy: [SortDescriptor(\.sortIndex), SortDescriptor(\.createdAt)]))) ?? []
    }

    private func allLinks() -> [ClientTemplate] {
        (try? fetch(FetchDescriptor<ClientTemplate>())) ?? []
    }

    /// The templates in `place`, in their order.
    func templates(in place: TemplatePlace) -> [Template] {
        TemplatePlaces(links: allLinks()).templates(allTemplates(), in: place)
    }

    /// The place of `template`; the Library when it has no link.
    func place(of template: Template) -> TemplatePlace {
        TemplatePlaces(links: allLinks()).place(of: template)
    }

    /// Room for one more template in `place`: the limit (SPEC D8) counts each place on its own, as a coach
    /// keeps a Library and templates for every client.
    func hasRoom(in place: TemplatePlace) -> Bool {
        templates(in: place).count < Limits.maxTemplates
    }

    /// Links a new template to `place` (nothing to do for the Library).
    func put(_ template: Template, in place: TemplatePlace) {
        if case .client(let clientID) = place {
            insert(ClientTemplate(clientID: clientID, templateID: template.id))
        }
    }

    /// An independent copy of `template` in `place`, at its end; a name already there gets " (2)".
    /// Nil when the place is full. Saves.
    @discardableResult
    func copy(_ template: Template, to place: TemplatePlace) -> Template? {
        let existing = templates(in: place)
        guard existing.count < Limits.maxTemplates else { return nil }
        let names = existing.map(\.name)
        let name = names.contains(template.name)
            ? ExerciseName.copyName(of: template.name, otherNames: names) : template.name
        let sortIndex = (allTemplates().map(\.sortIndex).max() ?? -1) + 1
        let copy = Template(name: name, definition: template.definition, sortIndex: sortIndex)
        insert(copy)
        put(copy, in: place)
        saveOrReport()
        return copy
    }

    /// A copy right after the original in the same place, "Name (2)"; false when the place is full.
    func duplicateInPlace(_ template: Template) -> Bool {
        let place = place(of: template)
        let existing = templates(in: place)
        guard existing.count < Limits.maxTemplates else { return false }
        let name = ExerciseName.copyName(of: template.name, otherNames: existing.map(\.name))
        for other in allTemplates() where other.sortIndex > template.sortIndex {
            other.sortIndex += 1
        }
        let copy = Template(name: name, definition: template.definition, sortIndex: template.sortIndex + 1)
        insert(copy)
        put(copy, in: place)
        saveOrReport()
        return true
    }

    /// Deletes the template with its link. Its sessions stay, without a template under its name. Saves.
    func deleteTemplate(_ template: Template) {
        let id = template.id
        for link in allLinks() where link.templateID == id { delete(link) }
        let sessions = (try? fetch(FetchDescriptor<ClientSession>(predicate: #Predicate { $0.templateID == id }))) ?? []
        for session in sessions {
            session.name = template.name
            session.templateID = nil
            session.updatedAt = .now
        }
        delete(template)
        saveOrReport()
    }

    /// Deletes the client with their templates and sessions (DESIGN V2). Saves.
    func deleteClient(_ client: Client) {
        let clientID = client.id
        for session in sessions(of: clientID) { delete(session) }
        let links = allLinks().filter { $0.clientID == clientID }
        let templateIDs = Set(links.map(\.templateID))
        for template in allTemplates() where templateIDs.contains(template.id) { delete(template) }
        for link in links { delete(link) }
        delete(client)
        saveOrReport()
    }
}

/// Splits templates by place, for views that already hold the templates and links from `@Query`.
struct TemplatePlaces {
    private let clientByTemplate: [UUID: UUID]

    init(links: [ClientTemplate]) {
        // Two links for one template can only come from a sync race; the first one wins.
        clientByTemplate = Dictionary(links.map { ($0.templateID, $0.clientID) }, uniquingKeysWith: { first, _ in first })
    }

    func place(of template: Template) -> TemplatePlace {
        clientByTemplate[template.id].map(TemplatePlace.client) ?? .library
    }

    func templates(_ templates: [Template], in place: TemplatePlace) -> [Template] {
        templates.filter { self.place(of: $0) == place }
    }
}

/// What the Session sheet offers (DESIGN V3): the client's templates, then Library templates. Picking a Library
/// one copies it to the client on save, so no "assign" step comes first. A Library template whose name the client
/// already has is left out: the client's one may be tuned, and a second copy would only be "… (2)".
struct TemplateChoices {
    let client: [Template]
    let library: [Template]

    init(places: TemplatePlaces, templates: [Template], clientID: UUID) {
        client = places.templates(templates, in: .client(clientID))
        let names = Set(client.map(\.name))
        library = places.templates(templates, in: .library).filter { !names.contains($0.name) }
    }

    func isLibrary(_ id: UUID?) -> Bool {
        library.contains { $0.id == id }
    }
}
