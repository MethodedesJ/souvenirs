import XCTest

final class OptionsEcranTests: XCTestCase {
    func test_explication() {
        let app = lancer("-apparence", "claire")
        ouvrirOptions(app)
        capturer(app, "options-claire")
        app.buttons["Explication : Couper les vidéos"].tap()
        let texte = app.staticTexts["Un clip plus long que cette durée est coupé, sans être accéléré. Elle ne peut pas dépasser la durée filmée."]
        XCTAssertTrue(texte.waitForExistence(timeout: 5))
        capturer(app, "options-fenetre")
        app.buttons["Compris"].tap()
        XCTAssertTrue(texte.waitForNonExistence(timeout: 5))
        app.swipeUp()
        app.swipeUp()
        capturer(app, "options-claire-bas")
    }

    func test_duree_refusee() {
        let app = lancer("-apparence", "sombre")
        ouvrirOptions(app)
        capturer(app, "options-sombre")
        app.sliders["Couper les vidéos"].adjust(toNormalizedSliderPosition: 1)
        XCTAssertTrue(app.staticTexts["Durée limitée"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Tes clips sont filmés en 1,0 s maximum. Augmente d'abord la durée max filmée."].exists)
        capturer(app, "options-duree-refusee")
        app.buttons["Compris"].tap()
        XCTAssertEqual(app.sliders["Couper les vidéos"].value as? String, "1,0 s")
    }

    /// Les trois réglages de durée existent ensemble.
    func test_condenser() {
        let app = lancer("-apparence", "claire")
        ouvrirOptions(app)
        XCTAssertTrue(app.sliders["Couper les vidéos"].exists)
        XCTAssertTrue(app.sliders["Accélérer les vidéos"].exists)
        let condenser = app.sliders["Condenser les vidéos"]
        XCTAssertEqual(condenser.value as? String, "Non")
        // Le robot ne sait pas lire « Non » comme une position : son premier geste s'arrête en route.
        for _ in 0..<4 where condenser.value as? String != "0,3 s" { condenser.adjust(toNormalizedSliderPosition: 0) }
        XCTAssertEqual(condenser.value as? String, "0,3 s")
        app.buttons["Fermer"].firstMatch.tap()
        // Quatre photos d'une seconde, trois clips d'une seconde ramenés à 0,3 s.
        XCTAssertTrue(app.staticTexts["7 souvenirs, 4,9 s"].waitForExistence(timeout: 5))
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

    func test_ajuster() {
        let app = lancer("-apparence", "claire", "-ajuster-saturation", "90", "-ajuster-chaleur", "60")
        ouvrirOptions(app)
        XCTAssertEqual(app.buttons["Ajuster l'image"].value as? String, "2 réglages")
        app.buttons["Ajuster l'image"].tap()
        XCTAssertTrue(app.sliders["Exposition"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.images["Aperçu"].waitForExistence(timeout: 10))
        capturer(app, "ajuster-regle")
        app.sliders["Exposition"].adjust(toNormalizedSliderPosition: 0)
        XCTAssertEqual(app.sliders["Exposition"].value as? String, "-100")
        app.buttons["Explication : Exposition"].tap()
        XCTAssertTrue(app.buttons["Compris"].waitForExistence(timeout: 5))
        app.buttons["Compris"].tap()
        app.buttons["Réinitialiser"].tap()
        XCTAssertEqual(app.sliders["Exposition"].value as? String, "0")
        capturer(app, "ajuster-neutre")
        app.buttons["Fermer"].firstMatch.tap()
        XCTAssertTrue(app.sliders["Exposition"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.buttons["Ajuster l'image"].value as? String, "Aucun")
    }

    /// Au plus grand texte, « Compris » reste atteignable.
    func test_fenetre_en_tres_grand_texte() {
        let app = lancer("-apparence", "sombre", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
        ouvrirOptions(app)
        app.buttons["Explication : Souvenirs gardés"].tap()
        XCTAssertTrue(app.buttons["Compris"].waitForExistence(timeout: 5))
        capturer(app, "fenetre-tres-grand-texte")
        app.swipeUp()
        XCTAssertTrue(app.buttons["Compris"].isHittable)
        app.buttons["Compris"].tap()
        XCTAssertTrue(app.buttons["Compris"].waitForNonExistence(timeout: 5))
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
