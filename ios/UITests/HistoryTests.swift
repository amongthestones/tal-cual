import XCTest

final class HistoryTests: XCTestCase {
    @MainActor func testReadingHistoryFromAMac() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "History")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "[2026-01-02 09:12] The second one is my favorite.\n[2026-01-03 10:20] ¿Quedamos el jueves?\n"
            .write(to: folder.appending(path: "Mac.txt"), atomically: true, encoding: .utf8)
        let app = XCUIApplication()
        app.launchArguments = ["-historyFolder", folder.path]
        app.launch()
        let tab = app.buttons["History"]
        // The iPad hides the list in portrait.
        if !tab.waitForExistence(timeout: 5), app.buttons["Show Sidebar"].exists { app.buttons["Show Sidebar"].tap() }
        XCTAssert(tab.waitForExistence(timeout: 5))
        tab.tap()
        let entry = app.staticTexts["The second one is my favorite."]
        XCTAssert(entry.waitForExistence(timeout: 5))
        keep("list")
        entry.firstMatch.tap()
        XCTAssert(app.buttons["Copy"].waitForExistence(timeout: 5))
        keep("entry")
        app.buttons["Save as Note"].tap()
        // An editable note with the same words.
        let note = app.textViews.firstMatch
        XCTAssert(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.value as? String, "The second one is my favorite.")
        keep("note")
    }

    @MainActor private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
