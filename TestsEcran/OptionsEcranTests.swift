import XCTest

final class OptionsEcranTests: XCTestCase {
    func test_explication() {
        let app = lancer("-apparence", "claire")
        ouvrirOptions(app)
        capturer(app, "options-claire")
        app.buttons["Explication : Durée d'une vidéo"].tap()
        let texte = app.staticTexts["Temps gardé de chaque clip. Il ne peut pas dépasser la durée filmée."]
        XCTAssertTrue(texte.waitForExistence(timeout: 5))
        capturer(app, "options-fenetre")
        app.buttons["Compris"].tap()
        XCTAssertTrue(texte.waitForNonExistence(withTimeout: 5))
        app.swipeUp()
        app.swipeUp()
        capturer(app, "options-claire-bas")
    }

    func test_duree_refusee() {
        let app = lancer("-apparence", "sombre")
        ouvrirOptions(app)
        capturer(app, "options-sombre")
        app.sliders["Durée d'une vidéo"].adjust(toNormalizedSliderPosition: 1)
        XCTAssertTrue(app.staticTexts["Durée limitée"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Tes clips sont filmés en 1,0 s maximum. Augmente d'abord la durée max filmée."].exists)
        capturer(app, "options-duree-refusee")
        app.buttons["Compris"].tap()
        XCTAssertEqual(app.sliders["Durée d'une vidéo"].value as? String, "1,0 s")
    }

    func test_option_gardee_apres_relance() {
        var app = lancer()
        ouvrirOptions(app)
        app.buttons["Souvenirs gardés"].tap()
        app.buttons["Un par jour"].tap()
        XCTAssertEqual(app.buttons["Souvenirs gardés"].value as? String, "Un par jour")
        app.terminate()
        app = lancer("-demo", "gardee")
        ouvrirOptions(app)
        XCTAssertEqual(app.buttons["Souvenirs gardés"].value as? String, "Un par jour")
    }

    func test_grand_texte() {
        let app = lancer("-apparence", "claire", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL")
        capturer(app, "capture-grand-texte")
        ouvrirMois(app)
        capturer(app, "mois-grand-texte")
        app.buttons["Options"].tap()
        XCTAssertTrue(app.staticTexts["La vidéo"].waitForExistence(timeout: 10))
        capturer(app, "options-grand-texte")
    }
}
