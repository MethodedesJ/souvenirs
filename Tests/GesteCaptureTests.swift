import XCTest
@testable import Souvenirs

final class GesteCaptureTests: XCTestCase {
    private var geste = GesteCapture()

    func test_seuil() {
        XCTAssertEqual(geste.appuyer(a: 0), .commencerFilm)
        XCTAssertEqual(geste.relacher(a: 0.29), .prendrePhoto)
        XCTAssertEqual(geste.appuyer(a: 0), .commencerFilm)
        XCTAssertEqual(geste.relacher(a: 0.3), .terminerFilm)
    }

    func test_deux_taps_rapides() {
        var actions: [GesteCapture.Action] = []
        for t in [0.0, 0.15] {
            actions.append(geste.appuyer(a: t))
            actions.append(geste.relacher(a: t + 0.05))
        }
        XCTAssertEqual(actions, [.commencerFilm, .prendrePhoto, .commencerFilm, .prendrePhoto])
    }

    func test_duree_max_puis_doigt_leve() {
        _ = geste.appuyer(a: 0)
        XCTAssertEqual(geste.dureeMaxAtteinte(), .terminerFilm)
        XCTAssertEqual(geste.relacher(a: 1.2), .rien)
        XCTAssertEqual(geste.dureeMaxAtteinte(), .rien)
    }

    func test_pas_de_prise_pendant_l_ecriture() {
        _ = geste.appuyer(a: 0)
        _ = geste.relacher(a: 0.5)
        XCTAssertEqual(geste.appuyer(a: 0.6), .rien)
        XCTAssertEqual(geste.relacher(a: 0.7), .rien)
        geste.filmEcrit()
        XCTAssertEqual(geste.appuyer(a: 0.8), .commencerFilm)
    }

    func test_zoom_en_montant_le_doigt() {
        XCTAssertEqual(GesteCapture.zoom(depart: 1, montee: 8), 1, "un doigt qui tremble ne zoome pas")
        XCTAssertEqual(GesteCapture.zoom(depart: 1, montee: 102), 2, accuracy: 0.001)
        XCTAssertEqual(GesteCapture.zoom(depart: 2, montee: 102), 4, accuracy: 0.001)
        XCTAssertEqual(GesteCapture.zoom(depart: 1, montee: 2000), 8)
        XCTAssertEqual(GesteCapture.zoom(depart: 3, montee: -500), 3, "descendre le doigt ne dézoome pas")
    }

    func test_interruption() {
        _ = geste.appuyer(a: 0)
        XCTAssertEqual(geste.interrompre(a: 0.1), .jeterFilm)
        XCTAssertEqual(geste.interrompre(a: 0.2), .rien)
        _ = geste.appuyer(a: 1)
        XCTAssertEqual(geste.interrompre(a: 1.6), .terminerFilm)
    }
}
