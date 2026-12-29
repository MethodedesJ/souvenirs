import XCTest

extension XCTestCase {
    /// Lance l'app sur les faux souvenirs de la maquette, datés du lundi 28 décembre 2026.
    func lancer(_ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = (arguments.contains("-demo") ? [] : ["-demo", "neuve"]) + arguments
        app.launch()
        XCTAssertTrue(app.buttons["Déclencheur"].waitForExistence(timeout: 60))
        return app
    }

    func ouvrirMois(_ app: XCUIApplication) {
        app.buttons["Souvenirs"].tap()
        XCTAssertTrue(app.staticTexts["Décembre 2026"].waitForExistence(timeout: 10))
        // Laisse la page finir de glisser.
        sleep(1)
    }

    func ouvrirOptions(_ app: XCUIApplication) {
        ouvrirMois(app)
        app.buttons["Options"].tap()
        XCTAssertTrue(app.staticTexts["La vidéo"].waitForExistence(timeout: 10))
    }

    func capturer(_ app: XCUIApplication, _ nom: String) {
        // Laisse finir les fondus.
        sleep(1)
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = nom
        image.lifetime = .keepAlways
        add(image)
    }
}
