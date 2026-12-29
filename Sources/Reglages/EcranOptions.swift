import SwiftUI

struct EcranOptions: View {
    @Bindable var journal: Journal
    /// Ce que la caméra sait filmer. Vide si on ne le sait pas : tout est alors proposé.
    let filmables: [Filmable]
    @State private var ajusterOuvert = false
    @Environment(\.dismiss) private var fermer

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
        .fenetre($journal.message, visible: !ajusterOuvert)
        .presentationDragIndicator(.hidden)
        .sheet(isPresented: $ajusterOuvert) { EcranAjuster(journal: journal) }
    }

    @ViewBuilder private func ligne(_ reglage: Reglage) -> some View {
        switch reglage {
        case .souvenirsGardes: menu(reglage, $journal.options.souvenirsGardes, SouvenirsGardes.allCases, \.nom)
        case .dureePhoto: curseur(reglage, journal.options.dureePhoto, Options.bornesDuree, secondes) { journal.options.dureePhoto = $0 }
        case .dureeVideo: curseur(reglage, journal.options.dureeVideo, Options.bornesDuree, secondes, fixer: fixerDureeVideo)
        case .dureeCondensee:
            curseur(reglage, journal.options.dureeCondensee, Options.bornesDuree, { $0 == Options.bornesDuree.upperBound ? "Non" : secondes($0) }) {
                journal.options.dureeCondensee = $0
            }
        case .vitesseVideo: curseur(reglage, journal.options.vitesseVideo, Options.bornesVitesse, vitesse) { journal.options.vitesseVideo = $0 }
        case .format: menu(reglage, $journal.options.format, FormatVideo.allCases, \.nom)
        case .cadrage: menu(reglage, $journal.options.cadrage, Cadrage.allCases, \.nom)
        case .sonGarde: menu(reglage, $journal.options.sonGarde, [true, false]) { $0 ? "Gardé" : "Coupé" }
        case .dateAffichee: menu(reglage, $journal.options.dateAffichee, [false, true]) { $0 ? "Oui" : "Non" }
        case .qualiteFinale: menu(reglage, $journal.options.qualiteFinale, QualiteVideo.allCases, \.nom)
        case .ajuster:
            let nombre = journal.options.ajustements.count
            let texte = nombre == 0 ? "Aucun" : "\(nombre) réglage\(nombre > 1 ? "s" : "")"
            rangee(reglage) {
                Button { ajusterOuvert = true } label: { Pastille(texte: texte, symbole: "chevron.right") }
                    .accessibilityLabel(reglage.titre)
                    .accessibilityValue(texte)
            }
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

    private func expliquer(_ message: Message) { journal.message = message }

    private func rangee(_ reglage: Reglage, @ViewBuilder valeur: () -> some View) -> some View {
        Rangee(titre: reglage.titre, explication: reglage.explication, expliquer: expliquer, valeur: valeur)
    }

    private func menu<V: Hashable>(_ reglage: Reglage, _ choix: Binding<V>, _ valeurs: [V], _ nom: @escaping (V) -> String) -> some View {
        rangee(reglage) {
            Menu {
                Picker(reglage.titre, selection: choix) {
                    ForEach(valeurs, id: \.self) { Text(nom($0)).tag($0) }
                }
            } label: {
                Pastille(texte: nom(choix.wrappedValue), symbole: "chevron.down")
            }
            .accessibilityLabel(reglage.titre)
            .accessibilityValue(nom(choix.wrappedValue))
        }
    }

    private func curseur(_ reglage: Reglage, _ valeur: Int, _ bornes: ClosedRange<Int>, _ nom: @escaping (Int) -> String,
                         fixer: @escaping (Int) -> Void) -> some View {
        Curseur(titre: reglage.titre, explication: reglage.explication, expliquer: expliquer, valeur: valeur, bornes: bornes, nom: nom, fixer: fixer)
    }
}
