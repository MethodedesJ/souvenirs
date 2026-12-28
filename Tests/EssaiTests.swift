import XCTest
@testable import Souvenirs

final class EssaiTests: XCTestCase {
    func test_la_note_se_relit_apres_reouverture() throws {
        let dossier = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let suite = UUID().uuidString
        defer {
            try? FileManager.default.removeItem(at: dossier)
            UserDefaults().removePersistentDomain(forName: suite)
        }

        let essai = Essai(dossier: dossier, reglages: UserDefaults(suiteName: suite)!)
        XCTAssertEqual(essai.lire().note, "")
        XCTAssertEqual(essai.lire().compteur, 0)
        try essai.ecrire("bonjour")
        try essai.ecrire("bonsoir")

        let rouvert = Essai(dossier: dossier, reglages: UserDefaults(suiteName: suite)!)
        XCTAssertEqual(rouvert.lire().note, "bonsoir")
        XCTAssertEqual(rouvert.lire().compteur, 2)
    }
}
