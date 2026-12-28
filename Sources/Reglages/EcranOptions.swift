import SwiftUI

struct EcranOptions: View {
    @Bindable var journal: Journal
    /// Ce que la caméra sait filmer. Vide si on ne le sait pas : tout est alors proposé.
    let filmables: [Filmable]
    @Environment(\.dismiss) private var fermer
    @Environment(\.dynamicTypeSize) private var tailleTexte

    var body: some View {
        VStack(spacing: 0) {
            Entete { fermer() } titre: {
                Text("Options").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            } droite: {}
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Groupe.allCases, id: \.self) { groupe in
                        Text(groupe.rawValue).font(.headline).foregroundStyle(Color.texte)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, 24).padding(.bottom, 4)
                        ForEach(Reglage.allCases.filter { $0.groupe == groupe }, id: \.self) { reglage in
                            ligne(reglage)
                            Color.trait.frame(height: 1)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
        }
        .background(Color.fond.ignoresSafeArea())
        .fenetre($journal.message)
        .presentationDragIndicator(.hidden)
    }

    @ViewBuilder private func ligne(_ reglage: Reglage) -> some View {
        switch reglage {
        case .souvenirsGardes: menu(reglage, $journal.options.souvenirsGardes, SouvenirsGardes.allCases, \.nom)
        case .dureePhoto: curseur(reglage, journal.options.dureePhoto, Options.bornesDuree, secondes) { journal.options.dureePhoto = $0 }
        case .dureeVideo: curseur(reglage, journal.options.dureeVideo, Options.bornesDuree, secondes, fixer: fixerDureeVideo)
        case .vitesseVideo: curseur(reglage, journal.options.vitesseVideo, Options.bornesVitesse, vitesse) { journal.options.vitesseVideo = $0 }
        case .format: menu(reglage, $journal.options.format, FormatVideo.allCases, \.nom)
        case .cadrage: menu(reglage, $journal.options.cadrage, Cadrage.allCases, \.nom)
        case .sonGarde: menu(reglage, $journal.options.sonGarde, [true, false]) { $0 ? "Gardé" : "Coupé" }
        case .dateAffichee: menu(reglage, $journal.options.dateAffichee, [false, true]) { $0 ? "Oui" : "Non" }
        case .qualiteFinale: menu(reglage, $journal.options.qualiteFinale, QualiteVideo.allCases, \.nom)
        case .dureeMaxFilmee: curseur(reglage, journal.options.dureeMaxFilmee, Options.bornesDureeMax, secondes) { journal.options.fixerDureeMaxFilmee($0) }
        case .qualitePhoto: menu(reglage, $journal.options.qualitePhoto, QualitePhoto.allCases, \.nom)
        case .qualiteVideo:
            menu(reglage, $journal.options.qualiteVideo, QualiteVideo.allCases.filter { filmable($0, journal.options.imagesParSeconde) }, \.nom)
        case .imagesParSeconde:
            menu(reglage, $journal.options.imagesParSeconde, [30, 60].filter { filmable(journal.options.qualiteVideo, $0) }) { "\($0)" }
        case .compression: menu(reglage, $journal.options.compression, Compression.allCases, \.nom)
        case .finDeJournee: menu(reglage, $journal.options.finDeJournee, Array(Options.bornesFinDeJournee)) { $0 == 0 ? "Minuit" : "\($0) h" }
        case .apparence: menu(reglage, $journal.options.apparence, Apparence.allCases, \.nom)
        case .copieDansPhotos:
            menu(reglage, $journal.options.copieDansPhotos, [true, false]) { $0 ? "Oui" : "Non" }
            if journal.options.copieDansPhotos, AlbumPhotos.refuse {
                Text("Souvenirs n'a pas accès à Photos.").font(.subheadline).foregroundStyle(Color.texteSecondaire)
                BoutonReglages().padding(.vertical, 8)
            }
        }
    }

    private func filmable(_ qualite: QualiteVideo, _ ips: Int) -> Bool {
        filmables.isEmpty || filmables.contains(Filmable(qualite: qualite, ips: ips))
    }

    private func fixerDureeVideo(_ dixiemes: Int) {
        guard !journal.options.fixerDureeVideo(dixiemes) else { return }
        let limite = journal.options.dureeMaxFilmee
        _ = journal.options.fixerDureeVideo(limite)
        journal.message = Message(titre: "Durée limitée", texte: "Tes clips sont filmés en \(secondes(limite)) maximum. Augmente d'abord la durée max filmée.")
    }

    // MARK: Lignes

    /// Le nom à gauche, la valeur et le « ? » à droite. En très grand texte, la valeur passe dessous.
    private func rangee(_ reglage: Reglage, @ViewBuilder valeur: () -> some View) -> some View {
        let disposition = tailleTexte.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        return HStack(spacing: 8) {
            disposition {
                Text(reglage.titre).foregroundStyle(Color.texte).frame(maxWidth: .infinity, alignment: .leading)
                valeur()
            }
            Button { journal.message = Message(titre: reglage.titre, texte: reglage.explication) } label: {
                Text("?").font(.subheadline.weight(.semibold)).foregroundStyle(Color.texte)
                    .frame(width: 26, height: 26).overlay { Circle().strokeBorder(Color.texteSecondaire) }
                    .frame(width: 44, height: 44).contentShape(.rect)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            .accessibilityLabel("Explication : \(reglage.titre)")
            .padding(.trailing, -9)
        }
        .frame(minHeight: 52)
    }

    private func menu<V: Hashable>(_ reglage: Reglage, _ choix: Binding<V>, _ valeurs: [V], _ nom: @escaping (V) -> String) -> some View {
        rangee(reglage) {
            Menu {
                Picker(reglage.titre, selection: choix) {
                    ForEach(valeurs, id: \.self) { Text(nom($0)).tag($0) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(nom(choix.wrappedValue))
                    Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                }
                .font(.subheadline).foregroundStyle(Color.texte)
                .padding(.horizontal, 10).frame(minHeight: 36)
                .background(Color.panneau, in: .rect(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.trait) }
                .frame(minHeight: 44).contentShape(.rect)
            }
            .accessibilityLabel(reglage.titre)
            .accessibilityValue(nom(choix.wrappedValue))
        }
    }

    private func curseur(_ reglage: Reglage, _ valeur: Int, _ bornes: ClosedRange<Int>, _ nom: @escaping (Int) -> String,
                         fixer: @escaping (Int) -> Void) -> some View {
        VStack(spacing: 0) {
            rangee(reglage) {
                Text(nom(valeur)).font(.body.weight(.semibold)).monospacedDigit().foregroundStyle(Color.texte).accessibilityHidden(true)
            }
            // Sans `step`, qui dessinerait une graduation par dixième : l'arrondi se fait ici.
            Slider(value: Binding { Double(valeur) } set: { nouvelle in
                let dixiemes = Int(nouvelle.rounded())
                if dixiemes != valeur { fixer(dixiemes) }
            }, in: Double(bornes.lowerBound)...Double(bornes.upperBound))
            .tint(Color.accent)
            .padding(.bottom, 12)
            .accessibilityLabel(reglage.titre)
            .accessibilityValue(nom(valeur))
            .accessibilityAdjustableAction { sens in
                let voulue = valeur + (sens == .increment ? 1 : -1)
                if bornes.contains(voulue) { fixer(voulue) }
            }
        }
    }
}
