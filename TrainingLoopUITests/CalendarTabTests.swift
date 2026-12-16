import XCTest

/// The Calendar tab opens (SPEC D26). On iOS 18 its month grid, a LazyVGrid in a List row, looped the
/// list's layout and crashed the app the first time the tab showed, on an already booted simulator.
final class CalendarTabTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testCalendarTabOpens() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-UITesting", "YES",
            "-didSeedExamples", "YES",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US",
        ]
        app.launch()

        let calendar = app.tabBars.buttons["Calendar"]
        XCTAssertTrue(calendar.waitForExistence(timeout: 10))
        calendar.tap()
        XCTAssertTrue(app.buttons["Add Session"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Next Month"].exists)
    }
}
