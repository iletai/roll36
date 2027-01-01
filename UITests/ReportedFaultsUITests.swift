import XCTest

/// Faults found in 1.0.1 that only show in the running app.
final nonisolated class ReportedFaultsUITests: XCTestCase {
    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingSeen", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        return app
    }

    @MainActor
    private func loadRoll(_ app: XCUIApplication) {
        let load = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Load Portra'")).firstMatch
        if load.waitForExistence(timeout: 8) { load.tap() }
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
    }

    /// The camera kept the correction after a shot while the screen went back to 0.
    @MainActor
    func testExposureShownStaysAfterAShot() throws {
        let app = launch()
        loadRoll(app)
        let area = app.descendants(matching: .any)["Focus and exposure"].firstMatch
        XCTAssertTrue(area.waitForExistence(timeout: 8))
        area.tap()
        let start = area.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        start.press(forDuration: 0.05, thenDragTo: area.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
        let before = area.value as? String
        XCTAssertNotEqual(before, "0")
        app.buttons["Take photo"].tap()
        sleep(6)
        XCTAssertEqual(app.descendants(matching: .any)["Focus and exposure"].firstMatch.value as? String, before)
    }

    /// Settings sits on top of the camera, which still holds the roll that is being deleted.
    @MainActor
    func testDeletingEverythingLeavesAWorkingCamera() throws {
        let app = launch()
        loadRoll(app)
        app.buttons["Take photo"].tap()
        sleep(5)
        app.buttons["Settings"].tap()
        let delete = app.buttons["Delete all data"].firstMatch
        for _ in 0 ..< 6 where !delete.isHittable { app.swipeUp() }
        delete.tap()
        sleep(1)
        app.buttons.matching(identifier: "Delete all data").allElementsBoundByIndex.last?.tap()
        sleep(3)
        app.buttons["Done"].firstMatch.tap()
        sleep(3)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Load Portra'")).firstMatch.waitForExistence(timeout: 5))
    }
}
