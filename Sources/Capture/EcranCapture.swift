import AVFoundation
import SwiftUI

/// L'image, et le moins possible par-dessus. Pendant un film, il ne reste que le déclencheur.
struct EcranCapture: View {
    @Bindable var camera: Camera
    /// En dixièmes de seconde.
    let dureeMax: Int
    /// Hauteur de l'encoche, sous laquelle l'image passe.
    let haut: CGFloat
    /// Revient seul à faux si iOS interrompt le pincement.
    @GestureState private var pince = false

    private var utilisable: Bool { camera.etat == .prete || camera.etat == .demande }

    var body: some View {
        Color.black
            .overlay { vue }
            .overlay { if let prise = camera.prise, !prise.enregistree { Figee(prise: prise).id(prise.id) } }
            .overlay { if camera.eclairage { lumiere } }
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [.clear, .black.opacity(0.45)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 170).allowsHitTesting(false).opacity(camera.filme ? 0 : 1)
            }
            // Retirés, et pas seulement transparents : VoiceOver les lirait encore.
            .overlay(alignment: .topTrailing) { if utilisable, !camera.filme { boutons } }
            .overlay(alignment: .bottom) { declencheur.opacity(utilisable ? 1 : 0.4).padding(.bottom, 32) }
            .animation(.easeOut(duration: 0.15), value: camera.filme)
            .foregroundStyle(.white)
            .sensoryFeedback(.impact(weight: .light), trigger: camera.filmeDepuis) { $0 == nil && $1 != nil }
    }

    // MARK: Image

    @ViewBuilder private var vue: some View {
        switch camera.etat {
        // Montrée dès la demande : l'image paraît avec la première prise de vue, sans attendre le reste.
        case .demande, .prete:
            image
                .contentShape(.rect)
                .onTapGesture(count: 2, perform: camera.changerDeCote)
                .gesture(MagnifyGesture()
                    .updating($pince) { _, etat, _ in etat = true }
                    .onChanged { geste in
                        if !camera.pincement { camera.pincement = true }
                        camera.pincer(geste.magnification)
                    })
                .onChange(of: pince) { if !$1 { camera.pincement = false } }
        case .refusee:
            explication("Souvenirs a besoin de la caméra pour prendre tes photos et tes clips.") { BoutonReglages() }
        case .interrompue:
            explication("La caméra n'est pas disponible pour le moment.") {
                Button("Réessayer") { Task { await camera.demarrer() } }.buttonStyle(BoutonVide())
            }
        case .absente:
            explication("Aucune caméra sur cet appareil.") {}
        }
    }

    @ViewBuilder private var image: some View {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "camera") != nil {
            ImagePleine(image: Demo.imageCamera)
        } else {
            ApercuCamera(couche: camera.apercu)
        }
        #else
        ApercuCamera(couche: camera.apercu)
        #endif
    }

    /// Blanc partout pour une photo. Pendant un film, un halo laisse voir ce qu'on filme.
    private var lumiere: some View {
        Color.white
            .overlay { if camera.filme { RoundedRectangle(cornerRadius: 90).padding(48).blur(radius: 18).blendMode(.destinationOut) } }
            .compositingGroup()
            .allowsHitTesting(false)
    }

    private func explication(_ texte: String, @ViewBuilder action: () -> some View) -> some View {
        VStack(spacing: 16) {
            Text(texte).multilineTextAlignment(.center)
            action()
        }
        .padding(32)
    }

    // MARK: Commandes

    private var boutons: some View {
        VStack(spacing: 8) {
            BoutonRond(symbole: "arrow.triangle.2.circlepath", nom: "Changer de caméra", action: camera.changerDeCote)
            BoutonRond(symbole: camera.flash ? "bolt.fill" : "bolt.slash.fill", nom: "Flash") { camera.flash.toggle() }
                .foregroundStyle(camera.flash ? Color.accent : .white)
                .accessibilityValue(camera.flash ? "Activé" : "Coupé")
        }
        .padding(.top, max(haut, 16)).padding(.trailing, 14)
    }

    /// Le doigt se pose, l'anneau grossit. Passé le seuil, il devient rouge et se remplit jusqu'à la durée max.
    private var declencheur: some View {
        ZStack {
            Circle().fill(.white.opacity(camera.filmeDepuis != nil && !camera.filme ? 0.5 : 0)).padding(3)
            Circle().stroke(.white.opacity(camera.filme ? 0.6 : 1), lineWidth: 6)
            if camera.filme {
                Circle().fill(Color.film).padding(13)
                Arc(duree: Double(dureeMax) / 10)
            }
        }
        .frame(width: 80, height: 80)
        .scaleEffect(camera.filmeDepuis == nil ? 1 : 1.24)
        .animation(.spring(duration: 0.2, bounce: 0.4), value: camera.filmeDepuis == nil)
        .overlay { Doigt(pose: camera.appuyer, monte: camera.glisser, leve: camera.relacher).padding(-10) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Déclencheur")
        .accessibilityHint("Prend une photo")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { camera.photographier() }
        .accessibilityAction(named: "Filmer") { camera.appuyer() }
    }
}

/// Le temps filmé. Il part du seuil déjà écoulé, et se ferme à la durée max.
private struct Arc: View {
    let duree: Double
    @State private var ferme = false

    var body: some View {
        Circle().trim(from: 0, to: ferme ? 1 : GesteCapture.seuil / duree)
            .stroke(Color.film, style: StrokeStyle(lineWidth: 7, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .onAppear { withAnimation(.linear(duration: duree - GesteCapture.seuil)) { ferme = true } }
    }
}

/// L'image d'une prise, immobile le temps que son fichier soit écrit.
private struct Figee: View {
    let prise: Camera.Prise
    @State private var eclair = 0.0
    @Environment(\.accessibilityReduceMotion) private var calme

    var body: some View {
        ImagePleine(image: prise.image)
            .overlay { Color.white.opacity(eclair) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard prise.eclair else { return }
                eclair = calme ? 0.3 : 0.9
                withAnimation(.easeOut(duration: 0.26)) { eclair = 0 }
            }
    }
}

/// Suit le doigt dès qu'il se pose. Un geste SwiftUI, dans une page qui glisse, peut attendre avant de répondre : le début du clip serait perdu.
private struct Doigt: UIViewRepresentable {
    let pose: @MainActor () -> Void
    let monte: @MainActor (Double) -> Void
    let leve: @MainActor () -> Void

    @MainActor final class Suivi: NSObject {
        var doigt: Doigt
        private var depart = 0.0

        init(_ doigt: Doigt) { self.doigt = doigt }

        @objc func suivre(_ geste: UILongPressGestureRecognizer) {
            let hauteur = geste.location(in: nil).y
            switch geste.state {
            case .began:
                depart = hauteur
                doigt.pose()
            case .changed: doigt.monte(depart - hauteur)
            case .ended, .cancelled, .failed: doigt.leve()
            default: break
            }
        }
    }

    func makeCoordinator() -> Suivi { Suivi(self) }

    func makeUIView(context: Context) -> UIView {
        let vue = UIView()
        let geste = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Suivi.suivre))
        geste.minimumPressDuration = 0
        vue.addGestureRecognizer(geste)
        return vue
    }

    func updateUIView(_ vue: UIView, context: Context) { context.coordinator.doigt = self }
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
