import AVFoundation
import SwiftUI

struct EcranCapture: View {
    let journal: Journal
    let camera: Camera
    let ouvrirMois: () -> Void
    /// Revient seul à faux si iOS interrompt le geste.
    @GestureState private var appuye = false
    @State private var pose = false

    private var pris: Int { journal.parJour[journal.aujourdhui]?.count ?? 0 }

    var body: some View {
        VStack(spacing: 0) {
            Text(journal.aujourdhui.titre)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            vue
            progression
            commandes
        }
        .foregroundStyle(Color.texte)
        .background(Color.fond.ignoresSafeArea())
        .onChange(of: appuye) { if !$1 { lever() } }
    }

    /// Appelées par le geste lui-même : un tap très bref peut finir avant que l'écran n'ait vu `appuye` changer.
    private func poser() {
        guard !pose else { return }
        pose = true
        camera.appuyer()
    }

    private func lever() {
        guard pose else { return }
        pose = false
        camera.relacher()
    }

    // MARK: Image

    private var vue: some View {
        Color.panneau
            .overlay {
                switch camera.etat {
                // Montrée dès la demande : l'image paraît avec la première prise de vue, sans attendre le reste.
                case .demande, .prete: image
                case .refusee:
                    explication("Souvenirs a besoin de la caméra pour prendre tes photos et tes clips.") { BoutonReglages() }
                case .interrompue: explication("La caméra n'est pas disponible pour le moment.") {
                    Button("Réessayer") { Task { await camera.demarrer() } }.buttonStyle(BoutonVide())
                }
                case .absente: explication("Aucune caméra sur cet appareil.") {}
                }
            }
            .overlay(alignment: .bottom) { if let texte = etiquette { Etiquette(texte: texte).padding(16) } }
            .clipped()
    }

    @ViewBuilder private var image: some View {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "camera") != nil {
            Image(uiImage: Demo.imageCamera).resizable().scaledToFill()
        } else {
            ApercuCamera(couche: camera.apercu)
        }
        #else
        ApercuCamera(couche: camera.apercu)
        #endif
    }

    private var etiquette: String? {
        guard camera.etat == .prete else { return nil }
        if camera.filmeDepuis != nil { return camera.avis }
        return camera.avis ?? (pris == 0 ? "Tap : photo\nAppui long : vidéo" : nil)
    }

    private func explication(_ texte: String, @ViewBuilder action: () -> some View) -> some View {
        VStack(spacing: 16) {
            Text(texte).multilineTextAlignment(.center)
            action()
        }
        .padding(32)
    }

    // MARK: Commandes

    /// Le doigt se pose, le film commence. La barre attend le seuil : avant, c'est peut-être un tap.
    private var progression: some View {
        TimelineView(.animation(paused: camera.filmeDepuis == nil)) { instant in
            let ecoule = camera.filmeDepuis.map { instant.date.timeIntervalSince($0) } ?? 0
            let part = ecoule < GesteCapture.seuil ? 0 : min(1, ecoule * 10 / Double(journal.options.dureeMaxFilmee))
            Color.trait.overlay(alignment: .leading) {
                Color.film.scaleEffect(x: part, anchor: .leading)
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }

    private var commandes: some View {
        HStack {
            Button(action: ouvrirMois) {
                Text("\(pris) pris").monospacedDigit().frame(minWidth: 72, minHeight: 60, alignment: .leading).contentShape(.rect)
            }
            Spacer()
            declencheur
            Spacer()
            Button(action: camera.changerDeCote) {
                Image(systemName: "arrow.triangle.2.circlepath.camera").font(.title2).frame(minWidth: 72, minHeight: 60, alignment: .trailing).contentShape(.rect)
            }
            .accessibilityLabel("Changer de caméra")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var declencheur: some View {
        Circle().fill(Color.accent).padding(8)
            .overlay { Circle().strokeBorder(Color.accent, lineWidth: 3) }
            .frame(width: 76, height: 76)
            .scaleEffect(appuye ? 0.92 : 1)
            .contentShape(.circle)
            .gesture(DragGesture(minimumDistance: 0)
                .updating($appuye) { _, etat, _ in etat = true }
                .onChanged { _ in poser() }
                .onEnded { _ in lever() })
            .accessibilityElement()
            .accessibilityLabel("Déclencheur")
            .accessibilityHint("Prend une photo")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { camera.photographier() }
            .accessibilityAction(named: "Filmer") { camera.appuyer() }
    }
}

private struct Etiquette: View {
    let texte: String
    var body: some View {
        Text(texte).font(.subheadline).multilineTextAlignment(.center)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Color.fond, in: .rect(cornerRadius: 8))
    }
}

/// L'image en direct. La couche vient du moteur : cette vue ne fait que la montrer.
private struct ApercuCamera: UIViewRepresentable {
    let couche: AVCaptureVideoPreviewLayer

    final class Vue: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.sublayers?.first?.frame = bounds
            CATransaction.commit()
        }
    }

    func makeUIView(context: Context) -> Vue {
        let vue = Vue()
        vue.layer.addSublayer(couche)
        return vue
    }

    func updateUIView(_ vue: Vue, context: Context) {}
}
