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
}
