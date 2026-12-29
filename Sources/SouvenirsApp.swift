import SwiftUI

@main
struct SouvenirsApp: App {
    @State private var ouverture = Ouverture()

    var body: some Scene {
        WindowGroup {
            ZStack {
                Color.fond.ignoresSafeArea()
                if let journal = ouverture.journal, let camera = ouverture.camera {
                    Racine(journal: journal, camera: camera)
                } else if let erreur = ouverture.erreur {
                    VStack(spacing: 16) {
                        Text("Souvenirs n'arrive pas à ouvrir son dossier. Tes souvenirs ne sont pas effacés. \(erreur)")
                            .multilineTextAlignment(.center)
                        Button("Réessayer") { ouverture.ouvrir() }.buttonStyle(BoutonPlein())
                    }
                    .foregroundStyle(Color.texte)
                    .padding(24)
                }
            }
        }
    }
}

@MainActor @Observable
final class Ouverture {
    private(set) var journal: Journal?
    private(set) var camera: Camera?
    private(set) var erreur: String?

    init() { ouvrir() }

    func ouvrir() {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "demo") != nil {
            Task { installer(try! await Demo.journal()) }
            return
        }
        #endif
        do {
            let racine = URL.applicationSupportDirectory.appending(path: "Souvenirs")
            let journal = Journal(bibliotheque: try Bibliotheque(racine: racine), magasin: MagasinOptions(.standard), photos: AlbumPhotos())
            installer(journal)
            Task { await journal.charger() }
        } catch {
            erreur = error.localizedDescription
        }
    }

    private func installer(_ nouveau: Journal) {
        (journal, camera, erreur) = (nouveau, Camera(journal: nouveau), nil)
    }
}
