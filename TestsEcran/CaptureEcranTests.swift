import XCTest

/// Le simulateur n'a pas de caméra : seuls l'écran et ses messages sont vus ici.
final class CaptureEcranTests: XCTestCase {
    func test_sans_camera() {
        let app = lancer("-apparence", "claire")
        XCTAssertTrue(app.staticTexts["Lundi 28"].exists)
        XCTAssertTrue(app.staticTexts["Aucune caméra sur cet appareil."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Déclencheur"].exists)
        XCTAssertTrue(app.buttons["Changer de caméra"].exists)
        capturer(app, "capture-claire")
    }

    func test_camera_refusee() {
        let app = lancer("-apparence", "sombre", "-camera", "refusee")
        XCTAssertTrue(app.staticTexts["Souvenirs a besoin de la caméra pour prendre tes photos et tes clips."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Ouvrir les Réglages"].exists)
        capturer(app, "capture-refusee")
    }

    /// Une image fixe tient lieu de caméra, pour comparer l'écran à la maquette.
    func test_apparence_avec_image() {
        var app = lancer("-apparence", "sombre", "-camera", "image")
        capturer(app, "capture-sombre")
        app.terminate()
        app = lancer("-apparence", "claire", "-camera", "image")
        capturer(app, "capture-claire-image")
    }
}
