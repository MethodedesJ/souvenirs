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

    /// `adjust` cherche le bouton d'après la valeur lue, et « Non » n'est pas une position. Le doigt part donc de `depart` et dépasse le bord.
    func tirerAuDebut(_ curseur: XCUIElement, depart: Double, _ valeur: String) {
        curseur.coordinate(withNormalizedOffset: CGVector(dx: depart, dy: 0.5))
            .press(forDuration: 0.2, thenDragTo: curseur.coordinate(withNormalizedOffset: CGVector(dx: -0.03, dy: 0.5)))
        XCTAssertEqual(curseur.value as? String, valeur)
    }

    /// `swipeRight` est si bref qu'un Mac en retard de 150 ms le reçoit d'un bloc, et iOS n'y voit pas un glissement.
    func glisser(_ app: XCUIApplication, de: Double, a: Double) {
        app.coordinate(withNormalizedOffset: CGVector(dx: de, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: a, dy: 0.5)), withVelocity: 600, thenHoldForDuration: 0)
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
