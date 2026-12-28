import CoreMedia
import XCTest
@testable import Souvenirs

final class AttenteTests: XCTestCase {
    /// Ouvrir le mois ou changer de caméra juste après un tap ne doit pas perdre la photo.
    func test_l_arret_attend_la_fin_de_la_prise() {
        var prise = true, fait: [String] = []
        let attente = Attente { prise }
        attente.executer { fait.append("arrêt") }
        attente.executer { fait.append("départ") }
        XCTAssertEqual(fait, [])
        attente.reprendre()
        XCTAssertEqual(fait, [])
        prise = false
        attente.reprendre()
        XCTAssertEqual(fait, ["arrêt", "départ"])
    }

    func test_sans_prise_rien_n_attend() {
        var fait = 0
        Attente { false }.executer { fait += 1 }
        XCTAssertEqual(fait, 1)
    }

    /// Une prise lancée par la première action retient la suivante.
    func test_une_nouvelle_prise_retient_la_suite() {
        var prise = true, fait: [String] = []
        let attente = Attente { prise }
        attente.executer { fait.append("un"); prise = true }
        attente.executer { fait.append("deux") }
        prise = false
        attente.reprendre()
        XCTAssertEqual(fait, ["un"])
    }

    func test_taille_des_photos() {
        func choisie(_ tailles: [(Int32, Int32)]) -> Int32? {
            Moteur.dimensionsPhoto(tailles.map { CMVideoDimensions(width: $0.0, height: $0.1) })?.width
        }
        XCTAssertEqual(choisie([(1920, 1080), (4032, 2268)]), 4032)
        // Plus large que 4032, mais moins de 12 millions de points.
        XCTAssertEqual(choisie([(1920, 1080), (4224, 2376), (5712, 3213)]), 4224)
        XCTAssertEqual(choisie([(8064, 4536)]), 8064)
        XCTAssertNil(choisie([]))
    }
}
