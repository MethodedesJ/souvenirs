import XCTest
@testable import Souvenirs

@MainActor
final class CopiePhotosTests: XCTestCase {
    private final class FauxPhotos: CopiePhotos, @unchecked Sendable {
        var recus: [String] = []
        var erreur: Error?
        func enregistrer(_ fichier: URL, video: Bool, prisLe: Date) async throws {
            if let erreur { throw erreur }
            recus.append("\(video ? "vidéo" : "photo") \(fichier.lastPathComponent) \(Int(prisLe.timeIntervalSince1970))")
        }
    }

    private let photos = FauxPhotos()
    private var journal: Journal!

    private var racine: URL!
    private var reglages: UserDefaults!

    override func setUp() async throws {
        (racine, reglages) = (dossierNeuf(), reglagesNeufs())
        try await relancer()
    }

    /// Ferme et rouvre l'app.
    private func relancer() async throws {
        journal = Journal(bibliotheque: try Bibliotheque(racine: racine), magasin: MagasinOptions(reglages), photos: photos)
        await journal.charger()
        _ = await journal.copie?.value
    }

    @discardableResult
    private func prendre(_ genre: Souvenir.Genre = .photo) async throws -> Souvenir {
        let fichier = journal.temporaire(genre == .photo ? "heic" : "mov")
        try Data("faux".utf8).write(to: fichier)
        let souvenir = try journal.ajouter(fichier, genre: genre, prisLe: Date(timeIntervalSince1970: 1000))
        await journal.copie?.value
        return souvenir
    }

    func test_chaque_ajout_est_copie() async throws {
        try await prendre()
        try await prendre(.video(dureeMs: 900))
        XCTAssertEqual(photos.recus, ["photo 1000000.heic 1000", "vidéo 1000001_900.mov 1000"])
    }

    func test_option_coupee() async throws {
        journal.options.copieDansPhotos = false
        try await prendre()
        XCTAssertEqual(photos.recus, [])
    }

    func test_la_video_du_mois_est_toujours_copiee() async throws {
        for active in [true, false] {
            journal.options.copieDansPhotos = active
            let copiee = await journal.copierVideo(de: Mois("2026-12")!)
            XCTAssertTrue(copiee)
        }
        XCTAssertEqual(photos.recus.count, 2)
    }

    func test_une_copie_ratee_garde_le_souvenir_et_le_dit() async throws {
        photos.erreur = CocoaError(.fileWriteOutOfSpace)
        let souvenir = try await prendre()
        XCTAssertEqual(journal.parJour[souvenir.jour], [souvenir])
        XCTAssertEqual(journal.message?.titre, "Copie dans Photos")
        XCTAssertEqual(journal.message?.reglages, false)
    }

    func test_le_refus_n_est_dit_qu_une_fois() async throws {
        photos.erreur = ErreurPhotos.refuse
        try await prendre()
        XCTAssertEqual(journal.message?.reglages, true)
        journal.message = nil
        try await prendre()
        XCTAssertNil(journal.message)
        XCTAssertEqual(journal.parJour.values.first?.count, 2)
    }

    func test_une_copie_ratee_est_reprise_au_lancement_suivant() async throws {
        photos.erreur = CocoaError(.fileWriteOutOfSpace)
        try await prendre()
        let supprimee = try await prendre()
        try journal.supprimer(supprimee)
        photos.erreur = nil

        journal.options.copieDansPhotos = false
        try await relancer()
        XCTAssertEqual(photos.recus, [], "option coupée entre-temps")
        journal.options.copieDansPhotos = true
        try await relancer()
        XCTAssertEqual(photos.recus, ["photo 1000000.heic 1000"])
        try await relancer()
        XCTAssertEqual(photos.recus.count, 1, "une copie réussie ne se refait pas")
    }

    func test_supprimer_ne_touche_pas_a_photos() async throws {
        let souvenir = try await prendre()
        photos.recus = []
        try journal.supprimer(souvenir)
        await journal.copie?.value
        XCTAssertEqual(photos.recus, [])
    }
}
