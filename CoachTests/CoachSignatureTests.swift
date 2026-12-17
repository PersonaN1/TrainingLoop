import Foundation
import Testing
@testable import Coach
import TrainingLoopCore

/// The Coach name and Coach ID (PLAN, decision 38; DESIGN V6).
@MainActor
struct CoachSignatureTests {
    private func freshDefaults() -> UserDefaults {
        let suite = "CoachSignatureTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test func nameIsNotSetAtFirst() {
        let signature = CoachSignature(defaults: freshDefaults())
        #expect(signature.name.isEmpty)
        #expect(!signature.hasName)
        #expect(signature.coachID == nil)
    }

    @Test func renameTrimsAndPersists() {
        let defaults = freshDefaults()
        CoachSignature(defaults: defaults).rename("  Ivan Petrov \n")

        let reopened = CoachSignature(defaults: defaults)
        #expect(reopened.name == "Ivan Petrov")
        #expect(reopened.hasName)
    }

    @Test func blankNameMeansNotSet() {
        let signature = CoachSignature(defaults: freshDefaults())
        signature.rename("Ivan")
        signature.rename("   ")
        #expect(!signature.hasName)
    }

    @Test func nameIsCutTo50Characters() {
        let signature = CoachSignature(defaults: freshDefaults())
        signature.rename(String(repeating: "Я", count: 49) + " Петров")
        #expect(signature.name == String(repeating: "Я", count: 49))
        signature.rename(String(repeating: "a", count: 80))
        #expect(signature.name.count == 50)
    }

    @Test func coachIDIsCreatedOnceAndKept() {
        let defaults = freshDefaults()
        let signature = CoachSignature(defaults: defaults)
        let id = signature.ensureCoachID()

        #expect(signature.ensureCoachID() == id)
        #expect(CoachSignature(defaults: defaults).coachID == id)
        #expect(CoachSignature(defaults: defaults).ensureCoachID() == id)
    }

    @Test func renamingKeepsTheCoachID() {
        let signature = CoachSignature(defaults: freshDefaults())
        let id = signature.ensureCoachID()
        signature.rename("Ivan")
        signature.rename("Ivan Petrov")
        #expect(signature.coachID == id)
    }

    /// With a Coach ID the link is written in format 2, with short IDs (SHIPMENT-FORMAT, section 10).
    @Test func signsAShipment() throws {
        let signature = CoachSignature(defaults: freshDefaults())
        signature.rename("Ivan Petrov")
        let shipment = Shipment(coachName: signature.name, coachID: signature.ensureCoachID(), templates: [
            .init(id: UUID(), name: "Legs", items: [.exercise(.init(ref: .builtin(1), sets: [PlannedSet(reps: 5)],
                                                                     restSeconds: 90))]),
        ])

        let decoded = try ShipmentCodec.shipment(from: #require(URL(string: ShipmentCodec.link(for: shipment))))
        #expect(decoded.coachName == "Ivan Petrov")
        #expect(decoded.coachID == signature.coachID)
    }
}
