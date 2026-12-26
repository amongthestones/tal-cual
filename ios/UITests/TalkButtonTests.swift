import XCTest

/// Real presses on the talk button. The simulator listens through the Mac's microphone, so a dictation ends in
/// a note if the room has sound and in the "nothing was heard" alert if not. Either means it reached the model.
@MainActor final class TalkButtonTests: XCTestCase {
    let app = XCUIApplication()
    var talk: XCUIElement { app.buttons["Tap or Hold to Talk"] }
    var stop: XCUIElement { app.buttons["Tap to Stop"] }

    var copiedNote: XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Copied'")).firstMatch }

    override func setUp() async throws {
        continueAfterFailure = false
        app.launch()
        XCTAssertTrue(talk.waitForExistence(timeout: 20))
    }

    private func finished() -> Bool {
        for _ in 1...30 {
            if app.alerts.firstMatch.exists || copiedNote.exists { return true }
            sleep(1)
        }
        return false
    }

    func testTapStartsAndSecondTapStops() {
        talk.tap()
        XCTAssertTrue(stop.waitForExistence(timeout: 3))
        sleep(2)
        XCTAssertTrue(stop.exists, "kept listening with no finger down")
        stop.tap()
        XCTAssertTrue(finished(), "the dictation reaches the model")
        XCTAssertFalse(stop.exists)
    }

    func testCancelButton() {
        talk.tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(talk.waitForExistence(timeout: 3))
        sleep(5)
        XCTAssertFalse(app.alerts.firstMatch.exists || copiedNote.exists, "nothing was transcribed")
    }

    func testHoldFinishesOnRelease() {
        // Long enough for the simulated iPad, whose mic takes about a second to deliver sound.
        talk.press(forDuration: 3)
        XCTAssertFalse(stop.exists)
        XCTAssertTrue(finished())
    }

    func testSlideUpCancels() {
        let start = talk.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: 1, thenDragTo: start.withOffset(.init(dx: 0, dy: -250)))
        XCTAssertFalse(stop.exists)
        sleep(5)
        XCTAssertFalse(app.alerts.firstMatch.exists || copiedNote.exists)
    }
}
