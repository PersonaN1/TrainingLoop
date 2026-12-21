import Foundation
import SwiftData
import Testing
import TrainingLoopCore
@testable import Coach

@MainActor
struct ClientTemplateTests {
    /// Held for the test's life: `mainContext` doesn't keep its container.
    let container: ModelContainer

    init() throws {
        container = try ModelContainer(
            for: Schema(versionedSchema: CoachSchemaV1.self),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    private var context: ModelContext { container.mainContext }

    private func libraryTemplate(_ name: String, index: Int = 0) -> Template {
        let template = Template(name: name, definition: TemplateDefinition(), sortIndex: index)
        context.insert(template)
        return template
    }

    private func client(_ name: String) -> Client {
        let client = Client(name: name)
        context.insert(client)
        return client
    }

    @Test func assignedCopyIsTheClientsAndLibraryKeepsTheOriginal() throws {
        let beginner = libraryTemplate("Beginner")
        let anna = client("Anna")
        let copy = try #require(context.copy(beginner, to: .client(anna.id)))
        #expect(copy.id != beginner.id)
        #expect(context.templates(in: .library).map(\.name) == ["Beginner"])
        #expect(context.templates(in: .client(anna.id)).map(\.name) == ["Beginner"])
        #expect(context.place(of: copy) == .client(anna.id))
    }

    @Test func sameNameAtTheClientGetsANumber() throws {
        let beginner = libraryTemplate("Beginner")
        let anna = client("Anna")
        context.copy(beginner, to: .client(anna.id))
        context.copy(beginner, to: .client(anna.id))
        #expect(context.templates(in: .client(anna.id)).map(\.name) == ["Beginner", "Beginner (2)"])
    }

    @Test func savedToLibraryIsAnIndependentCopy() throws {
        let anna = client("Anna")
        let own = libraryTemplate("Legs")
        context.put(own, in: .client(anna.id))
        let saved = try #require(context.copy(own, to: .library))
        #expect(context.templates(in: .library).map(\.id) == [saved.id])
        #expect(context.templates(in: .client(anna.id)).map(\.id) == [own.id])
    }

    @Test func duplicateStaysInItsPlace() {
        let anna = client("Anna")
        let own = libraryTemplate("Legs")
        context.put(own, in: .client(anna.id))
        #expect(context.duplicateInPlace(own))
        #expect(context.templates(in: .client(anna.id)).map(\.name) == ["Legs", "Legs (2)"])
        #expect(context.templates(in: .library).isEmpty)
    }

    @Test func limitCountsEachPlaceOnItsOwn() {
        let anna = client("Anna")
        for index in 0..<Limits.maxTemplates { _ = libraryTemplate("T\(index)", index: index) }
        #expect(!context.hasRoom(in: .library))
        #expect(context.hasRoom(in: .client(anna.id)))
    }

    @Test func deletingAClientDeletesTheirTemplatesOnly() throws {
        let beginner = libraryTemplate("Beginner")
        let anna = client("Anna")
        let boris = client("Boris")
        context.copy(beginner, to: .client(anna.id))
        context.copy(beginner, to: .client(boris.id))
        context.deleteClient(anna)
        #expect(try context.fetch(FetchDescriptor<Template>()).count == 2)
        #expect(try context.fetch(FetchDescriptor<ClientTemplate>()).map(\.clientID) == [boris.id])
        #expect(context.templates(in: .library).map(\.name) == ["Beginner"])
    }

    @Test func sessionChoicesOfferTheLibraryWithoutNamesTheClientHas() throws {
        let beginner = libraryTemplate("Beginner", index: 0)
        let strength = libraryTemplate("Strength", index: 1)
        let anna = client("Anna")
        let copy = try #require(context.copy(beginner, to: .client(anna.id)))
        let choices = TemplateChoices(places: TemplatePlaces(links: try context.fetch(FetchDescriptor<ClientTemplate>())),
                                      templates: try context.fetch(FetchDescriptor<Template>()), clientID: anna.id)
        #expect(choices.client.map(\.id) == [copy.id])
        #expect(choices.library.map(\.id) == [strength.id])
        #expect(choices.isLibrary(strength.id))
        #expect(!choices.isLibrary(copy.id))
        #expect(!choices.isLibrary(nil))
    }
}
