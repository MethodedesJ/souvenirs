import AVKit
import SwiftUI

/// Un souvenir en grand, avec sa suppression.
struct EcranSouvenir: View {
    let journal: Journal
    let souvenir: Souvenir
    @State private var image: UIImage?
    @State private var confirmation = false
    @State private var echec: String?
    @Environment(\.dismiss) private var fermer

    var body: some View {
        VStack(spacing: 0) {
            Entete { fermer() } titre: {
                Text(souvenir.jour.dateLongue).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            } droite: {}
            .padding(.bottom, 8)
            Group {
                if souvenir.estVideo {
                    Lecteur(fichier: souvenir.fichier)
                } else if let image {
                    Image(uiImage: image).resizable().scaledToFit()
                        .accessibilityLabel("Photo du \(souvenir.jour.dateLongue)")
                } else {
                    Color.clear
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Button("Supprimer") { confirmation = true }.buttonStyle(BoutonVide()).padding(16)
        }
        .background(Color.fond.ignoresSafeArea())
        .task { if !souvenir.estVideo { image = await Vignettes.image(souvenir.fichier, video: false, cote: 2600) } }
        .alert("Supprimer ce souvenir ?", isPresented: $confirmation) {
            Button("Supprimer", role: .destructive, action: supprimer)
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Il disparaît de l'app pour de bon. S'il a été copié dans Photos, la copie reste.")
        }
        .alert("Souvenir non supprimé", isPresented: Binding { echec != nil } set: { if !$0 { echec = nil } }) {
            Button("Compris") {}
        } message: {
            Text(echec ?? "")
        }
    }

    private func supprimer() {
        do {
            try journal.supprimer(souvenir)
            fermer()
        } catch {
            echec = error.localizedDescription
        }
    }
}

/// La vidéo du mois, en grand.
struct EcranLecture: View {
    let fichier: URL
    @Environment(\.dismiss) private var fermer

    var body: some View {
        VStack(spacing: 0) {
            Entete { fermer() } titre: {} droite: {}
            Lecteur(fichier: fichier)
        }
        .background(Color.fond.ignoresSafeArea())
    }
}

/// Lance la lecture à l'ouverture. Le son passe même en mode silencieux, comme dans Photos quand on lance une vidéo.
private struct Lecteur: View {
    let fichier: URL
    @State private var lecteur: AVPlayer?

    var body: some View {
        VideoPlayer(player: lecteur)
            .onAppear {
                try? AVAudioSession.sharedInstance().setCategory(.playback)
                lecteur = AVPlayer(url: fichier)
                lecteur?.play()
            }
            .onDisappear { lecteur?.pause() }
    }
}
