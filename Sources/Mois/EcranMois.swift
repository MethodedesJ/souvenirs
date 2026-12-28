import SwiftUI

struct EcranMois: View {
    @Bindable var journal: Journal
    let filmables: [Filmable]
    /// Vrai pendant la création : l'écran reste alors ouvert.
    @Binding var creation: Bool

    @State private var mois: Mois
    @State private var optionsOuvertes = false
    @State private var enGrand: Souvenir?
    @State private var lecture = false
    @State private var affiche: UIImage?
    @State private var avancement = 0.0
    @State private var tache: Task<Void, Never>?
    /// « Vidéo prête », jusqu'au prochain changement.
    @State private var etat: String?
    @Environment(\.dismiss) private var fermer

    init(journal: Journal, filmables: [Filmable], creation: Binding<Bool>) {
        self.journal = journal
        self.filmables = filmables
        _creation = creation
        _mois = State(initialValue: journal.aujourdhui.mois)
    }

    var body: some View {
        VStack(spacing: 0) {
            entete
            jours
            apercu
            bas
        }
        .background(Color.fond.ignoresSafeArea())
        .fenetre($journal.message, visible: !optionsOuvertes && enGrand == nil)
        .interactiveDismissDisabled(creation)
        .presentationDragIndicator(.hidden)
        .sheet(isPresented: $optionsOuvertes) { EcranOptions(journal: journal, filmables: filmables) }
        .fullScreenCover(item: $enGrand) { EcranSouvenir(journal: journal, souvenir: $0) }
        .fullScreenCover(isPresented: $lecture) { EcranLecture(fichier: journal.video(de: mois)) }
        .task(id: mois) { await chargerAffiche() }
        .onChange(of: mois) { etat = nil }
    }

    // MARK: Haut

    private var entete: some View {
        Entete { fermer() } titre: {
            HStack(spacing: 0) {
                fleche("chevron.left", "Mois précédent", mois.precedent)
                Text(mois.titre).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                fleche("chevron.right", "Mois suivant", mois.suivant)
            }
            .padding(.horizontal, 48)
        } droite: {
            Button { optionsOuvertes = true } label: {
                Image(systemName: "gearshape").font(.title3).frame(width: 44, height: 44, alignment: .trailing).contentShape(.rect)
            }
            .accessibilityLabel("Options")
        }
        .disabled(creation)
        .opacity(creation ? 0.4 : 1)
    }

    private func fleche(_ symbole: String, _ nom: String, _ cible: Mois) -> some View {
        let possible = journal.mois.contains(cible)
        return Button { mois = cible } label: {
            Image(systemName: symbole).font(.body.weight(.semibold)).frame(width: 36, height: 44).contentShape(.rect)
        }
        .accessibilityLabel(nom)
        .disabled(!possible)
        .opacity(possible ? 1 : 0.25)
    }

    // MARK: Jours

    private var jours: some View {
        ScrollViewReader { defilement in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(journal.jours(de: mois), id: \.self) { jour in
                        ligne(jour).id(jour)
                        Color.trait.frame(height: 1)
                    }
                }
                .padding(.horizontal, 16)
            }
            .overlay {
                if journal.jours(de: mois).isEmpty { Text("Aucun souvenir ce mois-ci").foregroundStyle(Color.texteSecondaire) }
            }
            .onChange(of: mois, initial: true) {
                if let dernier = journal.jours(de: mois).last { defilement.scrollTo(dernier, anchor: .bottom) }
            }
        }
        .disabled(creation)
    }

    private func ligne(_ jour: Jour) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(jour.numero)").font(.title3.weight(.semibold)).foregroundStyle(Color.texte)
                Text(jour.abrege).font(.caption).foregroundStyle(Color.texteSecondaire)
            }
            .frame(minWidth: 34, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let souvenirs = journal.parJour[jour] {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Diapositive.largeur, maximum: Diapositive.largeur), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(souvenirs) { souvenir in
                        Diapositive(souvenir: souvenir, cochee: journal.estCoche(souvenir)) {
                            journal.basculer(souvenir)
                            etat = nil
                        } agrandir: {
                            enGrand = souvenir
                        }
                    }
                }
            } else {
                Text("Aucun souvenir").font(.subheadline).foregroundStyle(Color.texteSecondaire)
                Spacer(minLength: 0)
            }
        }
        .padding(.vertical, 10)
    }

    // MARK: Bas

    private var apercu: some View {
        Color.panneau
            .frame(height: 132)
            .overlay {
                if creation {
                    VStack(spacing: 10) {
                        Text("Création de la vidéo, \(Int(avancement * 100)) %").monospacedDigit().foregroundStyle(Color.texte)
                        ProgressView(value: avancement).tint(Color.film).accessibilityHidden(true)
                    }
                    .padding(.horizontal, 32)
                } else if let affiche {
                    Button { lecture = true } label: {
                        Image(uiImage: affiche).resizable().scaledToFill()
                            .frame(maxWidth: .infinity).frame(height: 132).clipped()
                            .overlay {
                                Image(systemName: "play.fill").font(.title2).foregroundStyle(Color.surAccent)
                                    .frame(width: 52, height: 52).background(Color.accent, in: .circle)
                            }
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Lire la vidéo")
                } else {
                    Text("Aperçu de la vidéo").font(.subheadline).foregroundStyle(Color.texteSecondaire)
                }
            }
            .clipped()
    }

    private var bas: some View {
        VStack(spacing: 12) {
            VStack(spacing: 2) {
                Text(journal.resume(mois)).font(.body.weight(.semibold)).monospacedDigit().foregroundStyle(Color.texte)
                if let etat { Text(etat).font(.subheadline).foregroundStyle(Color.texteSecondaire) }
            }
            HStack(spacing: 10) {
                if creation {
                    Button("Annuler") { tache?.cancel() }.buttonStyle(BoutonVide())
                } else {
                    if affiche != nil {
                        ShareLink(item: journal.video(de: mois)) { Text("Partager") }.buttonStyle(BoutonVide())
                    }
                    Button("Créer la vidéo", action: creer).buttonStyle(BoutonPlein())
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    // MARK: Création

    private func chargerAffiche() async {
        affiche = await Vignettes.image(journal.video(de: mois), video: true, cote: 1000)
    }

    private func creer() {
        let mois = self.mois, retenus = journal.retenus(mois)
        guard !retenus.isEmpty else {
            journal.message = Message(titre: "Aucun souvenir coché", texte: ErreurMontage.aucunSouvenir.localizedDescription)
            return
        }
        let montage = Montage(souvenirs: retenus, options: journal.options)
        let sortie = journal.video(de: mois), temporaire = journal.temporaire("mp4")
        (avancement, etat, creation) = (0, nil, true)
        UIApplication.shared.isIdleTimerDisabled = true
        tache = Task {
            do {
                let ignores = try await enArrierePlan(expiration: { tache?.cancel() }) {
                    try await montage.creer(vers: sortie, temporaire: temporaire) { part in
                        Task { @MainActor in avancement = part }
                    }
                }
                await chargerAffiche()
                etat = "Vidéo prête"
                if !ignores.isEmpty {
                    journal.message = Message(titre: "Vidéo prête", texte: ignores.count == 1
                        ? "1 souvenir illisible n'y figure pas." : "\(ignores.count) souvenirs illisibles n'y figurent pas.")
                }
                Task { if await journal.copierVideo(de: mois), etat != nil { etat = "Vidéo prête, enregistrée dans Photos" } }
            } catch {
                // « Annuler » n'appelle pas de message : Mathis vient de le demander.
                if !Task.isCancelled || UIApplication.shared.applicationState == .background {
                    journal.message = Message(titre: "Vidéo non créée", texte: error.localizedDescription)
                }
            }
            UIApplication.shared.isIdleTimerDisabled = false
            creation = false
        }
    }
}
