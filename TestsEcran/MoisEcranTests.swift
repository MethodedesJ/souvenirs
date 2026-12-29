import XCTest

final class MoisEcranTests: XCTestCase {
    func test_decocher_recalcule() {
        let app = lancer("-apparence", "claire")
        ouvrirMois(app)
        XCTAssertTrue(app.staticTexts["7 souvenirs, 7,0 s"].exists)
        // Laisse aux vignettes le temps de se charger avant la capture.
        sleep(3)
        capturer(app, "mois-clair")
        app.buttons["Photo du 27, cochée"].tap()
        XCTAssertTrue(app.staticTexts["6 souvenirs, 6,0 s"].waitForExistence(timeout: 5))
        app.buttons["Photo du 27, décochée"].tap()
        XCTAssertTrue(app.staticTexts["7 souvenirs, 7,0 s"].waitForExistence(timeout: 5))
        app.swipeUp()
        XCTAssertTrue(app.buttons["Photo du 24, décochée"].waitForExistence(timeout: 5))
        capturer(app, "mois-clair-bas")
    }

    func test_un_par_jour() {
        let app = lancer("-apparence", "sombre", "-souvenirsGardes", "unParJour")
        ouvrirMois(app)
        XCTAssertTrue(app.staticTexts["3 souvenirs, 3,0 s"].exists)
        sleep(3)
        capturer(app, "mois-un-par-jour-sombre")
        app.buttons["Photo du 25, décochée"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Photo du 25, cochée"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["3 souvenirs, 3,0 s"].exists)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == 'Vidéo du 25, cochée'")).count, 0)
    }

    func test_supprimer_demande_confirmation() {
        let app = lancer("-apparence", "claire")
        ouvrirMois(app)
        app.buttons["Voir la photo du 27"].tap()
        XCTAssertTrue(app.buttons["Supprimer"].waitForExistence(timeout: 5))
        sleep(2)
        capturer(app, "souvenir-photo")
        app.buttons["Supprimer"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        capturer(app, "souvenir-suppression")
        app.alerts.buttons["Annuler"].tap()
        app.buttons["Fermer"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Photo du 27, cochée"].waitForExistence(timeout: 5))

        app.buttons["Voir la photo du 27"].tap()
        XCTAssertTrue(app.buttons["Supprimer"].waitForExistence(timeout: 5))
        app.buttons["Supprimer"].tap()
        app.alerts.buttons["Supprimer"].tap()
        XCTAssertTrue(app.staticTexts["6 souvenirs, 6,0 s"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Photo du 27, cochée"].exists)
    }

    func test_voir_un_clip() {
        let app = lancer("-apparence", "sombre")
        ouvrirMois(app)
        app.buttons["Voir la vidéo du 25"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Supprimer"].waitForExistence(timeout: 5))
        sleep(2)
        capturer(app, "souvenir-clip")
    }

    func test_creer() {
        let app = lancer("-apparence", "claire", "-qualiteFinale", "720")
        ouvrirMois(app)
        app.buttons["Créer la vidéo"].tap()
        XCTAssertTrue(app.buttons["Annuler"].waitForExistence(timeout: 10))
        capturer(app, "mois-creation")
        XCTAssertTrue(app.staticTexts["Vidéo prête"].waitForExistence(timeout: 240))
        XCTAssertTrue(app.buttons["Partager"].exists)
        sleep(2)
        capturer(app, "mois-prete")
        app.buttons["Lire la vidéo"].tap()
        XCTAssertTrue(app.buttons["Fermer"].waitForExistence(timeout: 5))
        sleep(2)
        capturer(app, "video-lue")
    }

    func test_annuler_la_creation() {
        let app = lancer("-dureePhoto", "30")
        ouvrirMois(app)
        app.buttons["Créer la vidéo"].tap()
        app.buttons["Annuler"].tap()
        XCTAssertTrue(app.buttons["Créer la vidéo"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Partager"].exists)
        XCTAssertFalse(app.buttons["Compris"].exists)
    }

    func test_rien_de_coche() {
        let app = lancer()
        ouvrirMois(app)
        let coches = app.buttons.matching(NSPredicate(format: "label ENDSWITH ', cochée'"))
        for _ in 0..<7 {
            if !coches.firstMatch.exists { app.swipeUp() }
            coches.firstMatch.tap()
        }
        XCTAssertTrue(app.staticTexts["Aucun souvenir coché"].waitForExistence(timeout: 5))
        app.buttons["Créer la vidéo"].tap()
        XCTAssertTrue(app.staticTexts["Coche au moins un souvenir."].waitForExistence(timeout: 5))
    }

    func test_navigation() {
        let app = lancer()
        ouvrirMois(app)
        XCTAssertFalse(app.buttons["Mois précédent"].isEnabled)
        XCTAssertFalse(app.buttons["Mois suivant"].isEnabled)
        app.buttons["Options"].tap()
        XCTAssertTrue(app.staticTexts["La vidéo"].waitForExistence(timeout: 5))
        app.buttons["Fermer"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["La vidéo"].waitForNonExistence(timeout: 5))
        app.buttons["Caméra"].tap()
        XCTAssertTrue(app.staticTexts["Décembre 2026"].waitForNonExistence(timeout: 5))

        // Rouvrir l'app ramène à la caméra, même depuis les options.
        ouvrirOptions(app)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.staticTexts["Décembre 2026"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["La vidéo"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Déclencheur"].isHittable)
    }
}
