import XCTest
@testable import Souvenirs

extension XCTestCase {
    /// Dossier neuf, effacé à la fin du test.
    func dossierNeuf() -> URL {
        let dossier = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: dossier) }
        return dossier
    }

    /// Réglages neufs, effacés à la fin du test.
    func reglagesNeufs() -> UserDefaults {
        let nom = UUID().uuidString
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: nom) }
        return UserDefaults(suiteName: nom)!
    }
}

extension Bibliotheque {
    /// Ajoute un faux fichier : le modèle ne regarde jamais son contenu.
    @discardableResult
    func ajouterFaux(_ genre: Souvenir.Genre, a heure: TimeInterval = 1_798_445_730, _ jour: String = "2026-12-28") throws -> Souvenir {
        let fichier = temporaire(genre == .photo ? "heic" : "mov")
        try Data("faux".utf8).write(to: fichier)
        return try ajouter(fichier, genre: genre, prisLe: Date(timeIntervalSince1970: heure), jour: Jour(jour)!)
    }
}
