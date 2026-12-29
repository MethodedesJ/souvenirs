import CoreImage
import SwiftUI

/// Les réglages de « Ajuster », avec le dernier souvenir pour voir l'effet.
struct EcranAjuster: View {
    @Bindable var journal: Journal
    @State private var source: CIImage?
    @State private var apercu: UIImage?
    @Environment(\.dismiss) private var fermer

    private static let contexte = CIContext()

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
        guard let source, let image = Self.contexte.createCGImage(ajuster(source, journal.options.ajustements), from: source.extent) else { return }
        apercu = UIImage(cgImage: image)
    }
}
