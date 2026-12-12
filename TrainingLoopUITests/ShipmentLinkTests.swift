import XCTest

/// A coach's link opening the app (SPEC D29): the preview, «Accept», the workouts in the list, and the errors.
/// The simulator doesn't check the domain for Universal Links, so the link comes in with `-OpenShipment`
/// (a Debug launch argument that goes through the same `open(_:)` as `onOpenURL`).
final class ShipmentLinkTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    struct Fixture: Decodable {
        let name: String
        let payload: String
    }

    /// The shared test links of TrainingLoopCore, read from the repository like the app's unit tests do.
    static func link(_ name: String) throws -> String {
        let url = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Packages/TrainingLoopCore/Tests/TrainingLoopCoreTests/Fixtures/shipments-v1.json")
        let fixtures = try JSONDecoder().decode([Fixture].self, from: Data(contentsOf: url))
        let payload = try XCTUnwrap(fixtures.first { $0.name == name }).payload
        return "https://personan1.github.io/TrainingLoop/s#\(payload)"
    }

    @MainActor
    func launch(_ link: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-UITesting", "YES",
            "-didSeedExamples", "YES",
            "-OpenShipment", link,
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US",
        ]
        app.launch()
        return app
    }

    @MainActor
    func testAcceptPutsTheCoachsWorkoutsInTheList() throws {
        let app = launch(try Self.link("full"))

        XCTAssertTrue(app.staticTexts["From Your Coach"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Coach: Алексей Тренер"].exists)
        XCTAssertTrue(app.staticTexts["Ноги + кор"].exists)
        XCTAssertTrue(app.staticTexts["Бег 5 км"].exists)

        app.buttons["Accept"].tap()
        XCTAssertFalse(app.staticTexts["From Your Coach"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.tabBars.buttons["Calendar"].isSelected)

        app.tabBars.buttons["Workouts"].tap()
        let legs = app.staticTexts["Ноги + кор"].firstMatch
        XCTAssertTrue(legs.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'from Алексей Тренер'"))
            .firstMatch.exists)

        legs.tap()
        XCTAssertTrue(app.staticTexts["from Алексей Тренер"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testDamagedLinkSaysSo() throws {
        let app = launch(try Self.link("cut short"))
        XCTAssertTrue(app.staticTexts["The link is damaged"].waitForExistence(timeout: 10))
        app.buttons["Done"].tap()
        XCTAssertFalse(app.staticTexts["The link is damaged"].waitForExistence(timeout: 2))
    }

    @MainActor
    func testNewerLinkAsksToUpdate() throws {
        let app = launch(try Self.link("newer format version"))
        XCTAssertTrue(app.staticTexts["Update TrainingLoop"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Open App Store"].exists)
    }

    @MainActor
    func testAnotherPageOfTheSiteIsIgnored() {
        let app = launch("https://personan1.github.io/TrainingLoop/privacy/")
        XCTAssertTrue(app.tabBars.buttons["Workouts"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["From Your Coach"].waitForExistence(timeout: 2))
    }
}
