import AVFoundation
import XCTest
@testable import Souvenirs

/// Sans caméra dans le simulateur : ce qui se vérifie de l'extérieur.
final class CameraTests: XCTestCase {
    @MainActor private func camera() throws -> Camera {
        Camera(journal: Journal(bibliotheque: try Bibliotheque(racine: dossierNeuf()), magasin: MagasinOptions(reglagesNeufs())))
    }

    @MainActor private func interrompre(_ camera: Camera, _ raison: AVCaptureSession.InterruptionReason) async throws {
        NotificationCenter.default.post(name: AVCaptureSession.wasInterruptedNotification, object: camera.session,
                                        userInfo: [AVCaptureSessionInterruptionReasonKey: raison.rawValue])
        try await Task.sleep(for: .milliseconds(200))
    }

    @MainActor func test_quitter_l_app_n_est_pas_une_panne() async throws {
        let camera = try camera()
        try await interrompre(camera, .videoDeviceNotAvailableInBackground)
        XCTAssertEqual(camera.etat, .demande)
        try await interrompre(camera, .videoDeviceInUseByAnotherClient)
        XCTAssertEqual(camera.etat, .interrompue)
    }

    /// `-camera` au lancement, comme dans les tests d'écran.
    @MainActor private func camera(_ fausse: String) async throws -> (Camera, Journal) {
        UserDefaults.standard.set(fausse, forKey: "camera")
        addTeardownBlock { UserDefaults.standard.removeObject(forKey: "camera") }
        let journal = Journal(bibliotheque: try Bibliotheque(racine: dossierNeuf()), magasin: MagasinOptions(reglagesNeufs()))
        let camera = Camera(journal: journal)
        await camera.demarrer()
        return (camera, journal)
    }

    @MainActor func test_retourner_une_camera_refusee_ne_fait_rien() async throws {
        let (camera, journal) = try await camera("refusee")
        camera.changerDeCote()
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(camera.etat, .refusee)
        XCTAssertNil(journal.message)
    }

    @MainActor func test_zoom() async throws {
        let (camera, _) = try await camera("image")
        camera.pincement = true
        camera.pincer(3)
        XCTAssertEqual(camera.zoom, 3)
        camera.pincement = false
        camera.pincement = true
        camera.pincer(0.5)
        XCTAssertEqual(camera.zoom, 1.5)
        camera.pincer(100)
        XCTAssertEqual(camera.zoom, 8)
        camera.pincer(0.001)
        XCTAssertEqual(camera.zoom, 1)
        camera.glisser(300)
        XCTAssertEqual(camera.zoom, 1, "le doigt ne zoome que pendant un film")
    }

    /// Une image restée figée ferait croire à une panne.
    @MainActor func test_l_image_figee_s_en_va() async throws {
        let (camera, journal) = try await camera("photo")
        camera.photographier()
        for _ in 0..<100 where camera.prise == nil { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertNotNil(camera.prise)
        for _ in 0..<100 where camera.prise != nil { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertNil(camera.prise)
        XCTAssertNil(journal.message)
        XCTAssertEqual(journal.parJour.values.first?.count, 1)
    }

    @MainActor func test_une_prise_ratee_ne_laisse_rien_a_l_ecran() async throws {
        let (camera, journal) = try await camera("image")
        camera.photographier()
        for _ in 0..<100 where journal.message == nil { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(journal.message?.titre, "Photo non enregistrée")
        XCTAssertNil(camera.prise)
    }

    /// iOS signale une erreur dès que l'aperçu est créé, avant même de savoir si la caméra est permise.
    @MainActor func test_une_camera_jamais_demarree_ne_se_relance_pas() async throws {
        let journal = Journal(bibliotheque: try Bibliotheque(racine: dossierNeuf()), magasin: MagasinOptions(reglagesNeufs()))
        let camera = Camera(journal: journal)
        NotificationCenter.default.post(name: AVCaptureSession.runtimeErrorNotification, object: camera.session)
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(camera.etat, .demande)
        XCTAssertNil(journal.message)
    }
}
