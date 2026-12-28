import XCTest

final class LancementEcranTests: XCTestCase {
    func test_l_app_s_ouvre() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["Souvenirs"].waitForExistence(timeout: 20))
    }
}
