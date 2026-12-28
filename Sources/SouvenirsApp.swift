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
            installer(Journal(bibliotheque: try Bibliotheque(racine: racine), magasin: MagasinOptions(.standard), photos: AlbumPhotos()))
        } catch {
            erreur = error.localizedDescription
        }
    }

    private func installer(_ nouveau: Journal) {
        (journal, camera, erreur) = (nouveau, Camera(journal: nouveau), nil)
    }
}

/// La capture dessous, le mois par-dessus.
struct Racine: View {
    @Bindable var journal: Journal
    let camera: Camera
    @State private var moisOuvert = false
    @State private var creation = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        EcranCapture(journal: journal, camera: camera) { moisOuvert = true }
            .fenetre($journal.message, visible: !moisOuvert)
            .sheet(isPresented: $moisOuvert) {
                EcranMois(journal: journal, filmables: camera.filmables, creation: $creation)
            }
            .onAppear { journal.options.apparence.appliquer() }
            .onChange(of: journal.options.apparence) { $1.appliquer() }
            .onChange(of: moisOuvert) { if $1 { camera.arreter() } else if phase == .active { demarrer() } }
            .onChange(of: phase, initial: true) {
                switch phase {
                case .active:
                    // Au tout premier affichage, la fenêtre peut ne pas exister encore.
                    journal.options.apparence.appliquer()
                    if !moisOuvert { demarrer() }
                case .background:
                    camera.interrompre()
                    // Rouvrir l'app ramène à la capture, sauf si une vidéo est en train de se créer.
                    if !creation { moisOuvert = false }
                default:
                    break
                }
            }
    }

    private func demarrer() { Task { await camera.demarrer() } }
}
