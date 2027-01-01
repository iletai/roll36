import XCTest

/// The ways through the app that people pay for or could lose photos on. Anchored on identifiers, so the language does not matter.
final nonisolated class FlowUITests: XCTestCase {
    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingSeen", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + extra
        app.launch()
        return app
    }

    @MainActor
    private func tap(_ id: String, in app: XCUIApplication, line: UInt = #line) {
        let button = app.buttons[id].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 30), "no \(id)", line: line)
        button.tap()
    }

    @MainActor
    private func loadRoll(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["camera.film"].waitForExistence(timeout: 30))
        if app.buttons["camera.load"].waitForExistence(timeout: 5) { app.buttons["camera.load"].tap() }
        XCTAssertTrue(app.buttons["camera.shutter"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testFirstLaunchSpeaksBothLanguages() {
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingSeen", "NO", "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
        app.launch()
        XCTAssertTrue(app.buttons["hello.start"].waitForExistence(timeout: 30))
        XCTAssertEqual(app.buttons["hello.start"].label, "Nạp cuộn đầu tiên")
        app.buttons["hello.language"].tap()
        XCTAssertEqual(app.buttons["hello.start"].label, "Load your first roll")
        app.buttons["hello.language"].tap()
        XCTAssertEqual(app.buttons["hello.start"].label, "Nạp cuộn đầu tiên")
    }

    @MainActor
    func testTappingALockedFilmOpensItsPage() {
        let app = launch()
        tap("tab.roll", in: app)
        tap("library.card.ektar100", in: app)
        XCTAssertTrue(app.buttons["film.detail.buy"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["film.detail.unlockAll"].exists)
    }

    @MainActor
    func testTheOfferOpensThePaywallAndCloses() {
        let app = launch()
        tap("tab.roll", in: app)
        tap("library.unlockAll", in: app)
        XCTAssertTrue(app.buttons["paywall.buy"].waitForExistence(timeout: 8))
        tap("paywall.close", in: app)
        XCTAssertTrue(app.buttons["library.card.portra400"].waitForExistence(timeout: 8))
    }

    /// 1.0: the camera kept the correction after a shot while the screen went back to 0.
    @MainActor
    func testExposureShownStaysAfterAShot() {
        let app = launch(["-look.language", "en"])
        loadRoll(app)
        let area = app.descendants(matching: .any)["Focus and exposure"].firstMatch
        XCTAssertTrue(area.waitForExistence(timeout: 8))
        area.tap()
        area.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            .press(forDuration: 0.05, thenDragTo: area.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
        let before = area.value as? String
        XCTAssertNotEqual(before, "0")
        tap("camera.shutter", in: app)
        sleep(5)
        XCTAssertEqual(app.descendants(matching: .any)["Focus and exposure"].firstMatch.value as? String, before)
        tap("camera.bias", in: app)
        XCTAssertEqual(app.descendants(matching: .any)["Focus and exposure"].firstMatch.value as? String, "0")
    }

    /// Settings sits on top of the camera, which still holds the roll that is being deleted.
    @MainActor
    func testDeletingEverythingLeavesAWorkingCamera() {
        let app = launch()
        loadRoll(app)
        tap("camera.shutter", in: app)
        sleep(3)
        tap("camera.settings", in: app)
        let delete = app.buttons["settings.delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 8))
        for _ in 0 ..< 5 where !delete.isHittable { app.swipeUp() }
        delete.tap()
        tap("ask.yes", in: app)
        sleep(2)
        tap("settings.close", in: app)
        XCTAssertTrue(app.buttons["camera.load"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.state, .runningForeground)
        tap("camera.load", in: app)
        XCTAssertTrue(app.buttons["camera.shutter"].waitForExistence(timeout: 8))
    }

    /// Seeded rolls: open one, go to a frame and back, then delete the roll.
    @MainActor
    func testARollCanBeOpenedAndDeleted() {
        let app = launch(["-demoSeed"])
        XCTAssertTrue(app.buttons["tab.tank"].waitForExistence(timeout: 90))
        app.buttons["tab.tank"].tap()
        let card = app.buttons["darkroom.roll"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        for _ in 0 ..< 4 where !card.isHittable { app.swipeUp() }
        let before = app.buttons.matching(identifier: "darkroom.roll").count
        card.tap()
        tap("sheet.frame", in: app)
        XCTAssertTrue(app.buttons["frame.save"].waitForExistence(timeout: 8))
        tap("frame.back", in: app)
        tap("sheet.delete", in: app)
        tap("ask.yes", in: app)
        XCTAssertTrue(app.buttons["tab.tank"].waitForExistence(timeout: 10))
        sleep(2)
        XCTAssertLessThan(app.buttons.matching(identifier: "darkroom.roll").count, before)
    }
}
