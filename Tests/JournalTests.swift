import XCTest
@testable import Souvenirs

@MainActor
final class JournalTests: XCTestCase {
    private var racine: URL!
    private var reglages: UserDefaults!
    /// Lundi 28 décembre 2026, 1 h du matin, heure de l'appareil.
    private var maintenant = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 1))!

    override func setUp() async throws {
        racine = dossierNeuf()
        reglages = reglagesNeufs()
    }

    private func ferme() throws -> Journal {
        Journal(bibliotheque: try Bibliotheque(racine: racine), magasin: MagasinOptions(reglages), maintenant: { self.maintenant })
    }

    private func journal() async throws -> Journal {
        let journal = try ferme()
        await journal.charger()
        return journal
    }

    private func prendre(_ journal: Journal, _ genre: Souvenir.Genre = .photo) throws -> Souvenir {
        let fichier = journal.temporaire("heic")
        try Data("faux".utf8).write(to: fichier)
        return try journal.ajouter(fichier, genre: genre, prisLe: maintenant)
    }

    func test_ajouter_supprimer_et_relire() async throws {
        let j = try await journal()
        let a = try prendre(j), b = try prendre(j)
        XCTAssertEqual(j.parJour, [j.aujourdhui: [a, b]])
        j.basculer(a)
        let relu = try await journal()
        XCTAssertEqual(relu.parJour, j.parJour)
        XCTAssertFalse(relu.estCoche(a))
        try j.supprimer(a)
        XCTAssertEqual(j.parJour, [j.aujourdhui: [b]])
        try j.supprimer(b)
        XCTAssertEqual(j.parJour, [:])
        let vide = try await journal()
        XCTAssertEqual(vide.parJour, [:])
    }

    /// L'app s'ouvre sur la caméra avant d'avoir relu les souvenirs : on peut en prendre un entre-temps.
    func test_un_souvenir_pris_avant_la_fin_de_la_lecture() async throws {
        let ancien = try prendre(try ferme())
        let j = try ferme()
        XCTAssertEqual(j.parJour, [:])
        let nouveau = try prendre(j)
        await j.charger()
        XCTAssertEqual(j.parJour, [j.aujourdhui: [ancien, nouveau]])
    }

    func test_resume() async throws {
        let j = try await journal(), mois = j.aujourdhui.mois
        XCTAssertEqual(j.resume(mois), "Aucun souvenir coché")
        _ = try prendre(j)
        XCTAssertEqual(j.resume(mois), "1 souvenir, 1,0 s")
        for _ in 1...6 { _ = try prendre(j) }
        XCTAssertEqual(j.resume(mois), "7 souvenirs, 7,0 s")
        XCTAssertEqual(j.retenus(mois).count, 7)
    }

    func test_jours_affiches() async throws {
        let bibliotheque = try Bibliotheque(racine: racine)
        try bibliotheque.ajouterFaux(.photo, "2026-11-28")
        try bibliotheque.ajouterFaux(.photo, "2026-12-25")
        let j = try await journal()
        XCTAssertEqual(j.jours(de: Mois("2026-12")!).map(\.numero), [25])
        XCTAssertEqual(j.jours(de: Mois("2026-11")!).map(\.numero), [28])
        XCTAssertEqual(j.jours(de: Mois("2026-10")!), [])
        XCTAssertEqual(j.mois, Mois("2026-11")!...Mois("2026-12")!)
    }

    func test_un_mois_neuf_est_vide() async throws {
        let j = try await journal()
        XCTAssertEqual(j.jours(de: Mois("2026-12")!), [])
        XCTAssertEqual(j.mois, Mois("2026-12")!...Mois("2026-12")!)
    }

    func test_fin_de_journee_ne_deplace_pas_l_existant() async throws {
        let j = try await journal()
        let photo = try prendre(j)
        j.options.finDeJournee = 2
        XCTAssertEqual(j.aujourdhui.texte, "2026-12-27")
        XCTAssertEqual(j.parJour, [Jour("2026-12-28")!: [photo]])
        // Le souvenir daté d'après « aujourd'hui » reste visible.
        XCTAssertEqual(j.jours(de: Mois("2026-12")!).map(\.numero), [28])
        XCTAssertEqual(try prendre(j).jour.texte, "2026-12-27")
    }

    func test_coches_illisibles() async throws {
        let photo = try prendre(try ferme())
        try Data("{".utf8).write(to: racine.appending(path: "coches.json"))
        let j = try await journal()
        XCTAssertTrue(j.estCoche(photo))
        XCTAssertEqual(j.parJour.count, 1)
    }

    func test_les_options_s_enregistrent() async throws {
        let j = try await journal()
        j.options.dureePhoto = 7
        XCTAssertEqual(try ferme().options.dureePhoto, 7)
    }
}
