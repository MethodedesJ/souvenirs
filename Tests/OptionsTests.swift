import XCTest
@testable import Souvenirs

final class OptionsTests: XCTestCase {
    func test_valeurs_par_defaut() {
        let o = Options()
        XCTAssertEqual(o.souvenirsGardes, .tous)
        XCTAssertEqual(o.dureePhoto, 10)
        XCTAssertEqual(o.dureeVideo, 10)
        XCTAssertEqual(o.dureeCondensee, 30)
        XCTAssertEqual(o.vitesseVideo, 10)
        XCTAssertEqual(o.format, .vertical)
        XCTAssertEqual(o.cadrage, .recadre)
        XCTAssertTrue(o.sonGarde)
        XCTAssertFalse(o.dateAffichee)
        XCTAssertEqual(o.qualiteFinale, .p1080)
        XCTAssertEqual(o.dureeMaxFilmee, 10)
        XCTAssertEqual(o.qualitePhoto, .haute)
        XCTAssertEqual(o.qualiteVideo, .p1080)
        XCTAssertEqual(o.imagesParSeconde, 30)
        XCTAssertEqual(o.compression, .moyenne)
        XCTAssertEqual(o.finDeJournee, 0)
        XCTAssertEqual(o.apparence, .automatique)
        XCTAssertTrue(o.copieDansPhotos)
        XCTAssertEqual(o.ajustements, [:])
    }

    func test_tout_se_relit() {
        var o = Options()
        o.souvenirsGardes = .unParJour
        o.dureePhoto = 7
        o.fixerDureeMaxFilmee(25)
        XCTAssertTrue(o.fixerDureeVideo(21))
        o.dureeCondensee = 7
        o.vitesseVideo = 15
        o.format = .carre
        o.cadrage = .bandes
        o.sonGarde = false
        o.dateAffichee = true
        o.qualiteFinale = .p2160
        o.qualitePhoto = .legere
        o.qualiteVideo = .p720
        o.imagesParSeconde = 60
        o.compression = .forte
        o.finDeJournee = 4
        o.apparence = .sombre
        o.copieDansPhotos = false
        o.ajustements = [.saturation: 40, .chaleur: -15, .nettete: 100]

        let reglages = reglagesNeufs()
        MagasinOptions(reglages).ecrire(o)
        XCTAssertEqual(MagasinOptions(reglages).lire(), o)
        o.ajustements = [.chaleur: 5]
        MagasinOptions(reglages).ecrire(o)
        XCTAssertEqual(MagasinOptions(reglages).lire(), o)
    }

    func test_ajustements_hors_bornes_a_la_lecture() {
        let reglages = reglagesNeufs()
        for cle in ["ajuster-saturation", "ajuster-nettete"] { reglages.set(-500, forKey: cle) }
        reglages.set(500, forKey: "ajuster-ombres")
        XCTAssertEqual(MagasinOptions(reglages).lire().ajustements, [.saturation: -100, .ombres: 100])
    }

    func test_une_option_nouvelle_ne_remet_pas_les_autres_a_zero() {
        let reglages = reglagesNeufs()
        var o = Options()
        o.dureePhoto = 7
        o.cadrage = .bandes
        MagasinOptions(reglages).ecrire(o)
        reglages.removeObject(forKey: "cadrage")
        reglages.set("inconnue", forKey: "format")

        let relues = MagasinOptions(reglages).lire()
        XCTAssertEqual(relues.dureePhoto, 7)
        XCTAssertEqual(relues.cadrage, .recadre)
        XCTAssertEqual(relues.format, .vertical)
    }

    func test_duree_video_limitee() {
        var o = Options()
        XCTAssertFalse(o.fixerDureeVideo(15))
        XCTAssertEqual(o.dureeVideo, 10)
        o.fixerDureeMaxFilmee(20)
        XCTAssertTrue(o.fixerDureeVideo(15))
        XCTAssertEqual(o.dureeVideo, 15)
        o.fixerDureeMaxFilmee(12)
        XCTAssertEqual(o.dureeVideo, 12)
    }

    func test_valeurs_hors_bornes_a_la_lecture() {
        let reglages = reglagesNeufs()
        let bornes: [(String, KeyPath<Options, Int>, Int, Int)] = [
            ("dureePhoto", \.dureePhoto, 3, 30), ("vitesseVideo", \.vitesseVideo, 10, 30), ("dureeCondensee", \.dureeCondensee, 3, 30),
            ("dureeMaxFilmee", \.dureeMaxFilmee, 10, 30), ("finDeJournee", \.finDeJournee, 0, 5),
        ]
        for (cle, valeur, mini, maxi) in bornes {
            reglages.set(-1, forKey: cle)
            XCTAssertEqual(MagasinOptions(reglages).lire()[keyPath: valeur], mini, cle)
            reglages.set(99, forKey: cle)
            XCTAssertEqual(MagasinOptions(reglages).lire()[keyPath: valeur], maxi, cle)
        }
        reglages.set(45, forKey: "imagesParSeconde")
        XCTAssertEqual(MagasinOptions(reglages).lire().imagesParSeconde, 30)
        reglages.set(12, forKey: "dureeMaxFilmee")
        reglages.set(20, forKey: "dureeVideo")
        XCTAssertEqual(MagasinOptions(reglages).lire().dureeVideo, 12)
    }

    func test_tailles() {
        var o = Options()
        XCTAssertEqual(o.tailleFinale, CGSize(width: 1080, height: 1920))
        o.format = .horizontal
        o.qualiteFinale = .p720
        XCTAssertEqual(o.tailleFinale, CGSize(width: 1280, height: 720))
        o.format = .carre
        o.qualiteFinale = .p2160
        XCTAssertEqual(o.tailleFinale, CGSize(width: 2160, height: 2160))
    }

    func test_debits() {
        XCTAssertEqual(debit(largeur: 1920, hauteur: 1080, ips: 30, compression: .faible), 15_552_000)
        XCTAssertEqual(debit(largeur: 1920, hauteur: 1080, ips: 30, compression: .moyenne), 9_331_200)
        XCTAssertEqual(debit(largeur: 1920, hauteur: 1080, ips: 30, compression: .forte), 4_976_640)
    }

    func test_reglages_expliques() {
        XCTAssertEqual(Reglage.allCases.count, 19)
        XCTAssertEqual(Set(Reglage.allCases.map(\.titre)).count, 19)
        for reglage in Reglage.allCases {
            XCTAssertFalse(reglage.explication.isEmpty, reglage.titre)
            XCTAssertNil((reglage.titre + reglage.explication).rangeOfCharacter(from: CharacterSet(charactersIn: "\u{2014}\u{00B7}")), reglage.titre)
        }
        XCTAssertEqual(Groupe.allCases.map { g in Reglage.allCases.filter { $0.groupe == g }.count }, [11, 6, 2])
    }

    func test_textes_des_valeurs() {
        XCTAssertEqual(secondes(7), "0,7 s")
        XCTAssertEqual(secondes(30), "3,0 s")
        XCTAssertEqual(vitesse(10), "×1")
        XCTAssertEqual(vitesse(15), "×1,5")
    }
}
