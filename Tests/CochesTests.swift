import XCTest
@testable import Souvenirs

final class CochesTests: XCTestCase {
    private func souvenir(_ id: String, _ genre: Souvenir.Genre = .photo) -> Souvenir {
        Souvenir(id: id, jour: Jour("2026-12-28")!, genre: genre, fichier: URL(filePath: "/\(id)"))
    }
    private lazy var a = souvenir("1")
    private lazy var b = souvenir("2", .video(dureeMs: 1000))
    private lazy var c = souvenir("3", .video(dureeMs: 1000))

    private func coches(_ coches: Coches, _ duJour: [Souvenir], _ mode: SouvenirsGardes) -> [String] {
        duJour.filter { coches.contient($0, parmi: duJour, mode: mode) }.map(\.id)
    }

    func test_tous_coches_au_depart() {
        var k = Coches()
        XCTAssertEqual(coches(k, [a, b, c], .tous), ["1", "2", "3"])
        k.basculer(b, parmi: [a, b, c], mode: .tous)
        XCTAssertEqual(coches(k, [a, b, c], .tous), ["1", "3"])
        k.basculer(b, parmi: [a, b, c], mode: .tous)
        XCTAssertEqual(coches(k, [a, b, c], .tous), ["1", "2", "3"])
    }

    func test_un_par_jour_preselectionne_la_premiere_video() {
        XCTAssertEqual(coches(Coches(), [a, b, c], .unParJour), ["2"])
        XCTAssertEqual(coches(Coches(), [a, souvenir("4")], .unParJour), ["1"])
    }

    func test_un_par_jour_remplace() {
        var k = Coches()
        k.basculer(c, parmi: [a, b, c], mode: .unParJour)
        XCTAssertEqual(coches(k, [a, b, c], .unParJour), ["3"])
        k.basculer(c, parmi: [a, b, c], mode: .unParJour)
        XCTAssertEqual(coches(k, [a, b, c], .unParJour), [])
    }

    func test_la_preselection_suit_tant_que_rien_n_est_choisi() {
        XCTAssertEqual(coches(Coches(), [a], .unParJour), ["1"])
        XCTAssertEqual(coches(Coches(), [a, b], .unParJour), ["2"])
    }

    func test_supprimer_le_choisi_represelectionne() {
        var k = Coches()
        k.basculer(c, parmi: [a, b, c], mode: .unParJour)
        k.oublier(c)
        XCTAssertEqual(coches(k, [a, b], .unParJour), ["2"])
    }

    func test_les_modes_gardent_leurs_coches() {
        var k = Coches()
        k.basculer(a, parmi: [a, b, c], mode: .tous)
        k.basculer(c, parmi: [a, b, c], mode: .unParJour)
        XCTAssertEqual(coches(k, [a, b, c], .tous), ["2", "3"])
        XCTAssertEqual(coches(k, [a, b, c], .unParJour), ["3"])
    }

    func test_duree_d_un_clip_court() {
        XCTAssertEqual(dureeMs(souvenir("1", .video(dureeMs: 437)), Options()), 437)
    }

    func test_duree_acceleree() {
        var o = Options()
        o.dureeCondensee = 7
        XCTAssertEqual(dureeMs(souvenir("1", .video(dureeMs: 1000)), o), 700)
        XCTAssertEqual(dureeMs(souvenir("1", .video(dureeMs: 3000)), o), 700, "le clip passe entier : rien n'est coupé")
        XCTAssertEqual(dureeMs(souvenir("1", .video(dureeMs: 500)), o), 500, "un clip déjà court n'est pas ralenti")
        o.dureeCondensee = 15
        XCTAssertEqual(dureeMs(souvenir("1", .video(dureeMs: 3000)), o), 1000, "condensé à 1,5 s puis coupé à 1 s")
        o.dureeCondensee = 30
        o.vitesseVideo = 20
        XCTAssertEqual(dureeMs(souvenir("1", .video(dureeMs: 1000)), o), 500)
        XCTAssertEqual(dureeMs(souvenir("1", .video(dureeMs: 3000)), o), 1000)
        XCTAssertEqual(dureeMs(a, o), 1000)
    }
}
