import SwiftUI

/// Les souvenirs à gauche, la caméra à droite, le menu dessous.
struct Racine: View {
    enum Page: Hashable { case souvenirs, camera }

    /// `ecart` va du milieu de l'écran au milieu de chaque bouton du menu.
    private static let hauteurMenu = 66.0, ecart = 66.0

    @Bindable var journal: Journal
    let camera: Camera
    @State private var page: Page? = .camera
    /// Vrai dès qu'un bord de la caméra paraît : elle démarre pendant le glissement, pas après.
    @State private var cameraVisible = true
    /// Un écran est ouvert par-dessus les souvenirs. Il montre lui-même les messages.
    @State private var couvert = false
    @State private var creation = false
    @Environment(\.scenePhase) private var phase

    private var pris: Int { journal.parJour[journal.aujourdhui]?.count ?? 0 }

    var body: some View {
        GeometryReader { ecran in
            VStack(spacing: 0) {
                pages(haut: ecran.safeAreaInsets.top)
                menu
            }
            .overlay {
                if let prise = camera.prise, prise.enregistree {
                    Envol(image: prise.image, menu: Self.hauteurMenu, decalage: -Self.ecart).id(prise.id)
                }
            }
            .ignoresSafeArea(edges: .top)
        }
        .background(Color.black.ignoresSafeArea())
        .fenetre($journal.message, visible: !couvert)
        .statusBarHidden(page == .camera)
        .persistentSystemOverlays(camera.filme ? .hidden : .automatic)
        .onChange(of: journal.options.apparence) { $1.appliquer() }
        .onChange(of: cameraVisible) { if !$1 { camera.arreter() } else if phase == .active { demarrer() } }
        .onChange(of: phase, initial: true) {
            switch phase {
            case .active:
                // Au tout premier affichage, la fenêtre peut ne pas exister encore.
                journal.options.apparence.appliquer()
                if cameraVisible { demarrer() }
            case .background:
                camera.interrompre()
                // Rouvrir l'app ramène à la caméra, sauf si une vidéo est en train de se créer.
                if !creation { page = .camera }
            default:
                break
            }
        }
    }

    private func demarrer() { Task { await camera.demarrer() } }

    private func pages(haut: CGFloat) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                EcranMois(journal: journal, filmables: camera.filmables, haut: haut, visible: page == .souvenirs, couvert: $couvert, creation: $creation)
                    .modifier(Feuillet(cachee: page != .souvenirs))
                    .id(Page.souvenirs)
                EcranCapture(camera: camera, dureeMax: journal.options.dureeMaxFilmee, haut: haut)
                    .environment(\.colorScheme, .dark)
                    .modifier(Feuillet(cachee: page != .camera))
                    .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView(axis: .horizontal)).minX < $0.size.width - 1 } action: { cameraVisible = $0 }
                    .id(Page.camera)
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        .defaultScrollAnchor(.trailing)
        .scrollIndicators(.hidden)
        .scrollDisabled(camera.filmeDepuis != nil || camera.pincement || creation)
    }

    // MARK: Menu

    private var menu: some View {
        HStack(spacing: 0) {
            if !camera.filme {
                onglet(.souvenirs, "Souvenirs", "photo.stack")
                    // Le compte change à l'arrivée de l'image, pas à son départ.
                    .symbolEffect(.bounce, value: arrives)
                    .overlay(alignment: .top) {
                        if arrives > 0 {
                            Text("\(arrives)").font(.caption2.weight(.semibold)).monospacedDigit().foregroundStyle(.black)
                                .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                                .background(.white, in: .capsule).offset(x: 15, y: 4).allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .accessibilityLabel("Souvenirs")
                    .accessibilityValue("\(pris) pris aujourd'hui")
                onglet(.camera, "Caméra", "camera")
                    .disabled(creation)
                    .opacity(creation ? 0.4 : 1)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.hauteurMenu)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .environment(\.colorScheme, .dark)
        .animation(.easeOut(duration: 0.15), value: camera.filme)
    }

    private var arrives: Int { camera.prise?.ajoutee == true ? pris - 1 : pris }

    private func onglet(_ cible: Page, _ nom: String, _ symbole: String) -> some View {
        Button { withAnimation(.snappy(duration: 0.3)) { page = cible } } label: {
            VStack(spacing: 3) {
                Image(systemName: page == cible ? "\(symbole).fill" : symbole).font(.system(size: 21)).frame(height: 26)
                Text(nom).font(.caption2)
            }
            .foregroundStyle(page == cible ? Color.white : .texteSecondaire)
            .frame(width: 2 * Self.ecart, height: Self.hauteurMenu)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(page == cible ? .isSelected : [])
    }
}

/// Une page de la largeur de l'écran, arrondie du côté du menu. Hors de l'écran, VoiceOver ne la lit pas.
private struct Feuillet: ViewModifier {
    let cachee: Bool
    func body(content: Content) -> some View {
        content
            .frame(maxHeight: .infinity)
            .clipShape(.rect(bottomLeadingRadius: 20, bottomTrailingRadius: 20))
            .containerRelativeFrame(.horizontal)
            .accessibilityHidden(cachee)
    }
}

/// L'image d'une prise file dans l'icône des souvenirs.
private struct Envol: View {
    let image: UIImage
    let menu: Double
    let decalage: Double
    @State private var parti = false
    @Environment(\.accessibilityReduceMotion) private var calme

    var body: some View {
        GeometryReader { cadre in
            let (largeur, hauteur) = (cadre.size.width, cadre.size.height - menu)
            let vole = parti && !calme
            ImagePleine(image: image)
                .frame(width: largeur, height: hauteur)
                .clipShape(.rect(cornerRadius: 20))
                .scaleEffect(vole ? 0.06 : 1)
                .position(x: largeur / 2 + (vole ? decalage : 0), y: vole ? hauteur + menu / 3 : hauteur / 2)
                .opacity(parti && calme ? 0 : 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { withAnimation(.timingCurve(0.5, 0, 0.3, 1, duration: Camera.envol)) { parti = true } }
    }
}
