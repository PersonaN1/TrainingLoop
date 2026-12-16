import Foundation
import SwiftData
import Testing
@testable import Coach

@MainActor
struct ClientTests {
    @Test(arguments: [
        ("@anna_k", "anna_k"), ("anna_k", "anna_k"), ("t.me/anna_k", "anna_k"),
        ("https://t.me/anna_k", "anna_k"), ("https://telegram.me/anna_k/", "anna_k"), ("  @Anna_K1 ", "Anna_K1"),
        ("", ""), ("   ", ""),
    ])
    func telegramUsernameIsReadFromAnyForm(input: String, expected: String) {
        #expect(ClientContact.telegramUsername(from: input) == expected)
    }

    @Test(arguments: ["@ann", "анна_котова", "anna k", "anna-k", String(repeating: "a", count: 33)])
    func notAUsernameIsRefused(input: String) {
        #expect(ClientContact.telegramUsername(from: input) == nil)
    }

    @Test func callAndTelegramLinks() {
        #expect(ClientContact.phoneURL("+7 (912) 345-67-89")?.absoluteString == "tel:+79123456789")
        #expect(ClientContact.phoneURL("8 912 345")?.absoluteString == "tel:8912345")
        #expect(ClientContact.phoneURL("") == nil)
        #expect(ClientContact.telegramURL("anna_k")?.absoluteString == "https://t.me/anna_k")
        #expect(ClientContact.telegramURL("") == nil)
    }

    @Test func initialsAreTwoLetters() {
        #expect(ClientContact.initials("Анна Котова") == "АК")
        #expect(ClientContact.initials("борис") == "Б")
        #expect(ClientContact.initials("Anna Maria Lopez") == "AM")
    }

    @Test func searchFindsNameTelegramAndPhone() {
        let client = Client(name: "Анна Котова")
        client.telegram = "anna_k"
        client.phone = "+7 912 345-67-89"
        #expect(ClientContact.matches(client, "котова"))
        #expect(ClientContact.matches(client, "@anna"))
        #expect(ClientContact.matches(client, "345 67"))
        #expect(!ClientContact.matches(client, "12"))
        #expect(!ClientContact.matches(client, "Борис"))
    }

    @Test func clientsSortByName() {
        let names = ClientContact.sorted(["Борис", "анна", "Вера", "Анна 2"].map { Client(name: $0) }).map(\.name)
        #expect(names == ["анна", "Анна 2", "Борис", "Вера"])
    }

    @Test func clientIsStoredAndArchived() throws {
        let container = try ModelContainer(
            for: Schema(versionedSchema: CoachSchemaV1.self),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = container.mainContext
        let client = Client(name: "Анна")
        context.insert(client)
        client.archivedAt = .now
        try context.save()
        let archived = try context.fetch(FetchDescriptor<Client>(predicate: #Predicate { $0.archivedAt != nil }))
        #expect(archived.map(\.name) == ["Анна"])
    }
}
