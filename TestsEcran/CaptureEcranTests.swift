import XCTest

/// Le simulateur n'a pas de caméra : une fausse image en tient lieu.
final class CaptureEcranTests: XCTestCase {
    func test_sans_camera() {
        let app = lancer("-apparence", "claire")
        XCTAssertTrue(app.staticTexts["Aucune caméra sur cet appareil."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Changer de caméra"].exists)
        capturer(app, "capture-absente")
    }

    func test_camera_refusee() {
        let app = lancer("-apparence", "claire", "-camera", "refusee")
        XCTAssertTrue(app.staticTexts["Souvenirs a besoin de la caméra pour prendre tes photos et tes clips."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Ouvrir les Réglages"].exists)
        capturer(app, "capture-refusee")
    }

    /// Sans vraie caméra la prise échoue, mais le message dit lequel des deux gestes a été compris.
    func test_tap_et_appui_long() {
        let app = lancer("-camera", "image")
        app.buttons["Déclencheur"].tap()
        XCTAssertTrue(app.staticTexts["Photo non enregistrée"].waitForExistence(timeout: 10))
        app.buttons["Compris"].tap()
        XCTAssertTrue(app.staticTexts["Photo non enregistrée"].waitForNonExistence(timeout: 5))
        app.buttons["Déclencheur"].press(forDuration: 2)
        XCTAssertTrue(app.staticTexts["Vidéo non enregistrée"].waitForExistence(timeout: 10))
    }

    func test_une_photo_rejoint_souvenirs() {
        let app = lancer("-camera", "photo")
        XCTAssertEqual(app.buttons["Souvenirs"].value as? String, "0 pris aujourd'hui")
        app.buttons["Déclencheur"].tap()
        let compte = expectation(for: NSPredicate(format: "value == \"1 pris aujourd'hui\""), evaluatedWith: app.buttons["Souvenirs"])
        wait(for: [compte], timeout: 15)
        capturer(app, "capture-apres-photo")
        ouvrirMois(app)
        XCTAssertTrue(app.buttons["Photo du 28, cochée"].waitForExistence(timeout: 5))
        capturer(app, "mois-apres-photo")
    }

    func test_glisser() {
        let app = lancer("-apparence", "claire", "-camera", "image")
        capturer(app, "capture-image")
        glisser(app, de: 0.1, a: 0.9)
        XCTAssertTrue(app.staticTexts["Décembre 2026"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Déclencheur"].waitForNonExistence(timeout: 5))
        glisser(app, de: 0.9, a: 0.1)
        XCTAssertTrue(app.buttons["Déclencheur"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Décembre 2026"].waitForNonExistence(timeout: 5))
    }

    func test_flash() {
        let app = lancer("-camera", "image")
        XCTAssertEqual(app.buttons["Flash"].value as? String, "Coupé")
        app.buttons["Flash"].tap()
        XCTAssertEqual(app.buttons["Flash"].value as? String, "Activé")
        capturer(app, "capture-flash")
    }

    /// Pendant un film, il ne reste que l'image et le déclencheur.
    func test_tout_disparait_pendant_un_film() {
        let app = lancer("-camera", "filme")
        XCTAssertTrue(app.buttons["Souvenirs"].waitForNonExistence(timeout: 5))
        for nom in ["Caméra", "Changer de caméra", "Flash"] { XCTAssertFalse(app.buttons[nom].exists, nom) }
        capturer(app, "capture-filme")
    }
}
