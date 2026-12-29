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
            HStack {
                BoutonRond(symbole: "xmark", nom: "Fermer") { fermer() }
                Spacer()
            }
            .padding(.horizontal, 12)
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
            HStack {
                Text(souvenir.jour.dateLongue).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Supprimer") { confirmation = true }.frame(minHeight: 44).contentShape(.rect)
            }
            .padding(.horizontal, 22).padding(.vertical, 10)
        }
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden()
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
            HStack {
                BoutonRond(symbole: "xmark", nom: "Fermer") { fermer() }
                Spacer()
                ShareLink(item: fichier) { Text("Partager").frame(minHeight: 44).contentShape(.rect) }
            }
            .padding(.leading, 12).padding(.trailing, 22)
            Lecteur(fichier: fichier)
        }
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden()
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
