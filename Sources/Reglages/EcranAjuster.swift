import CoreImage
import SwiftUI

private let contexte = CIContext()

/// Hors de l'écran principal : le doigt n'attend jamais l'image.
private func rendre(_ source: CIImage, _ valeurs: [Ajustement: Int]) async -> UIImage? {
    contexte.createCGImage(ajuster(source, valeurs), from: source.extent).map { UIImage(cgImage: $0) }
}

/// Les réglages de « Ajuster », avec le dernier souvenir pour voir l'effet.
struct EcranAjuster: View {
    @Bindable var journal: Journal
    @State private var source: CIImage?
    @State private var apercu: UIImage?
    @State private var enCalcul = false
    @Environment(\.dismiss) private var fermer

    var body: some View {
        VStack(spacing: 0) {
            Entete { fermer() } titre: {
                Text("Ajuster").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            } droite: {
                Button("Réinitialiser") { journal.options.ajustements = [:] }
                    .frame(minHeight: 44).contentShape(.rect)
                    .disabled(journal.options.ajustements.isEmpty)
                    .opacity(journal.options.ajustements.isEmpty ? 0.4 : 1)
            }
            if let apercu {
                Image(uiImage: apercu).resizable().scaledToFit()
                    .clipShape(.rect(cornerRadius: 10))
                    .frame(maxWidth: .infinity).frame(height: 260).padding(.vertical, 8)
                    .accessibilityLabel("Aperçu")
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Ajustement.allCases, id: \.self) { reglage in
                        Curseur(titre: reglage.titre, explication: reglage.explication, expliquer: { journal.message = $0 },
                                valeur: journal.options.ajustements[reglage] ?? 0, bornes: reglage.bornes, nom: { "\($0)" }) {
                            journal.options.ajustements[reglage] = $0 == 0 ? nil : $0
                        }
                        Color.trait.frame(height: 1)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
        }
        .background(Color.fond.ignoresSafeArea())
        .fenetre($journal.message)
        .presentationDragIndicator(.hidden)
        .task {
            guard let dernier = journal.parJour.values.joined().max() else { return }
            source = await Vignettes.image(dernier.fichier, video: dernier.estVideo, cote: 780).flatMap { CIImage(image: $0) }
            dessiner()
        }
        .onChange(of: journal.options.ajustements) { dessiner() }
    }

    private func dessiner() {
        guard let source, !enCalcul else { return }
        enCalcul = true
        Task {
            var faites: [Ajustement: Int]?
            // Le doigt a pu bouger pendant le calcul : seule la dernière position compte.
            while faites != journal.options.ajustements {
                let valeurs = journal.options.ajustements
                if let image = await rendre(source, valeurs) { apercu = image }
                faites = valeurs
            }
            enCalcul = false
        }
    }
}
