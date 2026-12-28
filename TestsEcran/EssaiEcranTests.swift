import XCTest

final class EssaiEcranTests: XCTestCase {
    func test_la_note_reste_apres_relance() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let note = app.textFields["note"]
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        note.tap()
        note.typeText("bonjour")
        app.buttons["Enregistrer"].tap()
        XCTAssertTrue(app.staticTexts["Note enregistrée"].waitForExistence(timeout: 5))
        capturer(app, "essai")

        app.terminate()
        app.launch()
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        XCTAssertEqual(note.value as? String, "bonjour")
    }

    private func capturer(_ app: XCUIApplication, _ nom: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = nom
        image.lifetime = .keepAlways
        add(image)
    }
}
