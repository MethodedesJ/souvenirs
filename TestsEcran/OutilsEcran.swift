import XCTest

extension XCTestCase {
    func capturer(_ app: XCUIApplication, _ nom: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = nom
        image.lifetime = .keepAlways
        add(image)
    }
}
