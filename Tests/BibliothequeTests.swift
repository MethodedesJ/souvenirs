import XCTest
@testable import Souvenirs

final class BibliothequeTests: XCTestCase {
    func test_un_souvenir_se_retrouve_apres_reouverture() throws {
        let racine = dossierNeuf()
        let bibliotheque = try Bibliotheque(racine: racine)
        let clip = try bibliotheque.ajouterFaux(.video(dureeMs: 1000), a: 200)
        let photo = try bibliotheque.ajouterFaux(.photo, a: 100)

        let relus = try Bibliotheque(racine: racine).charger()
        XCTAssertEqual(relus, [Jour("2026-12-28")!: [photo, clip]])
        XCTAssertEqual(try Data(contentsOf: photo.fichier), Data("faux".utf8))
    }

    func test_le_jour_ne_bouge_pas_avec_le_fuseau() throws {
        let avant = NSTimeZone.default
        defer { NSTimeZone.default = avant }
        NSTimeZone.default = TimeZone(identifier: "Indian/Reunion")!
        let racine = dossierNeuf()
        try Bibliotheque(racine: racine).ajouterFaux(.photo)

        NSTimeZone.default = TimeZone(identifier: "Europe/Paris")!
        XCTAssertEqual(try Bibliotheque(racine: racine).charger().keys.map(\.texte), ["2026-12-28"])
    }

    func test_un_fichier_inacheve_ou_inconnu_est_ignore() throws {
        let racine = dossierNeuf()
        let bibliotheque = try Bibliotheque(racine: racine)
        try Data("film".utf8).write(to: bibliotheque.temporaire("mov"))
        let jour = racine.appending(path: "2026-12-28")
        try FileManager.default.createDirectory(at: jour, withIntermediateDirectories: true)
        for nom in [".DS_Store", "note.txt", "abc.heic", "123.mov", "123_.mov", "12_34.heic"] {
            try Data().write(to: jour.appending(path: nom))
        }
        XCTAssertEqual(try bibliotheque.charger(), [:])
    }

    func test_les_restes_temporaires_partent_au_lancement() throws {
        let racine = dossierNeuf()
        let reste = try Bibliotheque(racine: racine).temporaire("mov")
        try Data("film".utf8).write(to: reste)
        _ = try Bibliotheque(racine: racine)
        XCTAssertFalse(FileManager.default.fileExists(atPath: reste.path))
    }

    func test_un_ajout_impossible_echoue_sans_trace() throws {
        let bibliotheque = try Bibliotheque(racine: dossierNeuf())
        XCTAssertThrowsError(try bibliotheque.ajouter(bibliotheque.temporaire("heic"), genre: .photo, prisLe: Date(), jour: Jour("2026-12-28")!))
        XCTAssertEqual(try bibliotheque.charger(), [:])
    }

    func test_deux_prises_dans_la_meme_milliseconde() throws {
        let bibliotheque = try Bibliotheque(racine: dossierNeuf())
        let ids = [try bibliotheque.ajouterFaux(.photo).id, try bibliotheque.ajouterFaux(.video(dureeMs: 500)).id]
        XCTAssertEqual(Set(ids).count, 2)
        XCTAssertEqual(try bibliotheque.charger().values.first?.map(\.id), ids)
    }

    func test_supprimer() throws {
        let bibliotheque = try Bibliotheque(racine: dossierNeuf())
        let photo = try bibliotheque.ajouterFaux(.photo)
        try bibliotheque.supprimer(photo)
        XCTAssertEqual(try bibliotheque.charger(), [:])
    }
}
