import SwiftUI

/// Les souvenirs jour par jour, le plus récent en haut, et la vidéo du mois en bas.
struct EcranMois: View {
    let journal: Journal
    let filmables: [Filmable]
    /// Hauteur de l'encoche et de l'heure, que la page laisse libre.
    let haut: CGFloat
    /// La page est à l'écran, pas la caméra.
    let visible: Bool
    /// Vrai quand un écran est ouvert par-dessus.
    @Binding var couvert: Bool
    /// Vrai pendant la création : on ne quitte alors pas la page.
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
    @Environment(\.dynamicTypeSize) private var tailleTexte

    init(journal: Journal, filmables: [Filmable], haut: CGFloat, visible: Bool, couvert: Binding<Bool>, creation: Binding<Bool>) {
        (self.journal, self.filmables, self.haut, self.visible) = (journal, filmables, haut, visible)
        _couvert = couvert
        _creation = creation
        _mois = State(initialValue: journal.aujourdhui.mois)
    }

    var body: some View {
        VStack(spacing: 0) {
            entete
            frise
            bas
        }
        .background(Color.fond)
        .sheet(isPresented: $optionsOuvertes) { EcranOptions(journal: journal, filmables: filmables) }
        .fullScreenCover(item: $enGrand) { EcranSouvenir(journal: journal, souvenir: $0) }
        .fullScreenCover(isPresented: $lecture) { EcranLecture(fichier: journal.video(de: mois)) }
        .onChange(of: optionsOuvertes || enGrand != nil || lecture) { couvert = $1 }
        .onChange(of: visible) {
            guard !creation else { return }
            (optionsOuvertes, enGrand, lecture, mois) = (false, nil, false, journal.aujourdhui.mois)
        }
        .task(id: mois) { await chargerAffiche() }
        // La vidéo déjà créée ne correspond plus à ce qui est choisi.
        .onChange(of: mois) { etat = nil }
        .onChange(of: journal.retenus(mois)) { etat = nil }
        .onChange(of: journal.options) { etat = nil }
    }

    // MARK: Haut

    private var entete: some View {
        HStack(spacing: 0) {
            fleche("chevron.left", "Mois précédent", mois.precedent)
            Text(mois.titre).font(.title3.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            fleche("chevron.right", "Mois suivant", mois.suivant)
            Spacer(minLength: 0)
            Button { optionsOuvertes = true } label: {
                Image(systemName: "slider.horizontal.3").font(.title3).frame(width: 44, height: 44).contentShape(.rect)
            }
            .accessibilityLabel("Options")
        }
        .foregroundStyle(Color.texte)
        .padding(.horizontal, 6).padding(.top, max(haut, 16)).padding(.bottom, 4)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .disabled(creation)
        .opacity(creation ? 0.4 : 1)
    }

    private func fleche(_ symbole: String, _ nom: String, _ cible: Mois) -> some View {
        let possible = journal.mois.contains(cible)
        return Button { mois = cible } label: {
            Image(systemName: symbole).font(.body.weight(.semibold)).frame(width: 40, height: 44).contentShape(.rect)
        }
        .accessibilityLabel(nom)
        .disabled(!possible)
        .opacity(possible ? 1 : 0.25)
    }

    // MARK: Frise

    private var frise: some View {
        let jours = journal.jours(de: mois)
        return ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(jours.reversed(), id: \.self) { ligne($0, dernier: $0 == jours.first) }
            }
            .padding(.trailing, 14).padding(.vertical, 8)
        }
        // Un autre mois repart du haut.
        .id(mois)
        .overlay {
            if jours.isEmpty { Text("Aucun souvenir ce mois-ci").foregroundStyle(Color.texteSecondaire) }
        }
        .disabled(creation)
    }

    private func ligne(_ jour: Jour, dernier: Bool) -> some View {
        let aujourdhui = jour == journal.aujourdhui
        return HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 0) {
                Text("\(jour.numero)").font(.title2.weight(.bold)).foregroundStyle(aujourdhui ? Color.accent : .texte)
                Text(aujourdhui ? "Auj." : jour.abrege.capitalized).font(.caption).foregroundStyle(Color.texteSecondaire)
            }
            .padding(.bottom, 4)
            .frame(width: 58)
            .background(Color.fond)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityElement(children: .combine)
            // Servie d'abord : sinon la grille se contente de la moitié de la ligne.
            .layoutPriority(1)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 3), spacing: 5) {
                ForEach(journal.parJour[jour] ?? []) { souvenir in
                    Tuile(souvenir: souvenir, cochee: journal.estCoche(souvenir)) { enGrand = souvenir } basculer: { journal.basculer(souvenir) }
                }
            }
        }
        .padding(.bottom, 20)
        .background(alignment: .topLeading) {
            if !dernier { Color.trait.frame(width: 2).padding(.leading, 28) }
        }
    }

    // MARK: Bas

    private var bas: some View {
        let disposition = tailleTexte.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return disposition {
            if let affiche, !creation {
                Button { lecture = true } label: {
                    ImagePleine(image: affiche)
                        .overlay { Image(systemName: "play.fill").font(.system(size: 14)).foregroundStyle(.white).shadow(radius: 2) }
                        .frame(width: 40, height: 52).clipShape(.rect(cornerRadius: 8)).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Lire la vidéo")
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(journal.resume(mois)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Color.texte)
                Text(creation ? "Création, \(Int(avancement * 100)) %" : etat ?? "Vidéo du mois")
                    .font(.caption).monospacedDigit().foregroundStyle(Color.texteSecondaire)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Group {
                if creation {
                    Button("Annuler") { tache?.cancel() }.buttonStyle(BoutonVide())
                } else if etat != nil {
                    ShareLink(item: journal.video(de: mois)) { Text("Partager") }.buttonStyle(BoutonPlein())
                } else {
                    Button("Créer la vidéo", action: creer).buttonStyle(BoutonPlein())
                }
            }
            .fixedSize()
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .overlay(alignment: .top) {
            Color.trait.frame(height: 1)
            if creation { Color.accent.frame(height: 2).scaleEffect(x: avancement, anchor: .leading) }
        }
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
                // « Annuler » n'appelle pas de message : on vient de le demander.
                if !Task.isCancelled || UIApplication.shared.applicationState == .background {
                    journal.message = Message(titre: "Vidéo non créée", texte: error.localizedDescription)
                }
            }
            UIApplication.shared.isIdleTimerDisabled = false
            creation = false
        }
    }
}
