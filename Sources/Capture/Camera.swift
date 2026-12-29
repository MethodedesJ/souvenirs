import AVFoundation
import Observation
import UIKit

/// Ce que l'écran de capture montre et commande.
@MainActor @Observable
final class Camera {
    enum Etat { case demande, refusee, prete, interrompue, absente }

    /// L'image figée d'une prise. Elle ne file dans Souvenirs qu'une fois son fichier à sa place.
    struct Prise: Identifiable {
        let id: UUID
        let image: UIImage
        let eclair: Bool
        let depuis = ContinuousClock.now
        /// Le souvenir est compté dans la journée.
        var ajoutee = false
        /// L'image s'envole.
        var enregistree = false
    }

    /// Temps que met l'image figée à rejoindre Souvenirs.
    static let envol = 0.5

    private(set) var etat = Etat.demande
    /// Heure du début de l'appui en cours.
    private(set) var filmeDepuis: Date?
    /// L'appui dure assez pour être un clip. Avant, c'est peut-être un tap.
    private(set) var filme = false
    private(set) var prise: Prise?
    private(set) var zoom = 1.0
    var flash = false
    /// La caméra avant n'a pas de flash : l'écran, blanc et au plus fort, en tient lieu.
    private(set) var eclairage = false
    /// Deux doigts sont posés sur l'image.
    var pincement = false { didSet { if pincement { zoomDepart = zoom } } }
    private(set) var filmables: [Filmable] = []

    var session: AVCaptureSession { moteur.session }
    var apercu: AVCaptureVideoPreviewLayer { moteur.apercu }

    private let journal: Journal
    private let moteur: Moteur
    private var geste = GesteCapture()
    private var position = AVCaptureDevice.Position.back
    private var orientation: AVCaptureDevice.RotationCoordinator?
    private var suivis: [NSKeyValueObservation] = []
    private var limite: Task<Void, Never>?
    private var prisLe = Date()
    private var zoomDepart = 1.0
    private var zoomFilm = 1.0
    private var luminosite: CGFloat = 1
    private var assezDePlace = true
    private var lancee = false
    #if DEBUG
    /// Tient lieu de caméra dans le simulateur : `-camera refusee|image|photo|filme` au lancement.
    private var fausse: String? { UserDefaults.standard.string(forKey: "camera") }
    #endif

    init(journal: Journal) {
        self.journal = journal
        let adresses = journal.adresses
        moteur = Moteur(adresse: { adresses("mov") })
        let centre = NotificationCenter.default
        for nom in [AVCaptureSession.wasInterruptedNotification, AVCaptureSession.interruptionEndedNotification, AVCaptureSession.runtimeErrorNotification] {
            centre.addObserver(forName: nom, object: session, queue: .main) { [weak self] avis in
                let raison = (avis.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int).flatMap(AVCaptureSession.InterruptionReason.init)
                MainActor.assumeIsolated { self?.sessionChangee(nom, raison) }
            }
        }
    }

    // MARK: Session

    func demarrer() async {
        #if DEBUG
        switch fausse {
        case "refusee": etat = .refusee; return
        case "image", "photo": etat = .prete; return
        case "filme": (etat, filmeDepuis, filme) = (.prete, Date(), true); return
        default: break
        }
        #endif
        guard AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil else { etat = .absente; return }
        guard await AVCaptureDevice.requestAccess(for: .video) else { etat = .refusee; return }
        let micro = AVCaptureDevice.authorizationStatus(for: .audio)
        await lancer(avecSon: micro == .authorized)
        // La caméra s'affiche d'abord, le micro se demande ensuite.
        if micro == .notDetermined, await AVCaptureDevice.requestAccess(for: .audio) { await lancer(avecSon: true) }
        if AVCaptureDevice.authorizationStatus(for: .audio) == .denied, journal.premiereFois("micro") {
            journal.message = Message(titre: "Clips sans son", texte: "Souvenirs n'a pas accès au micro. Tes clips seront enregistrés sans son.", reglages: true)
        }
        mesurerLaPlace()
    }

    func arreter() {
        interrompre()
        moteur.arreter()
    }

    func changerDeCote() {
        guard etat == .prete, filmeDepuis == nil else { return }
        position = position == .back ? .front : .back
        zoom = 1
        Task { await lancer(avecSon: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized) }
    }

    private func lancer(avecSon: Bool) async {
        lancee = true
        do {
            let appareil = try await moteur.demarrer(journal.options, position, avecSon: avecSon)
            if filmables.isEmpty { filmables = Moteur.filmables(.back) }
            suivre(appareil)
            moteur.zoomer(zoom)
            etat = .prete
        } catch {
            etat = .interrompue
            journal.message = Message(titre: "Caméra", texte: error.localizedDescription)
        }
    }

    /// L'interface reste droite, mais les images suivent le téléphone quand il est couché.
    private func suivre(_ appareil: AVCaptureDevice) {
        guard orientation?.device != appareil else { return }
        let nouvelle = AVCaptureDevice.RotationCoordinator(device: appareil, previewLayer: nil)
        orientation = nouvelle
        suivis = [nouvelle.observe(\.videoRotationAngleForHorizonLevelCapture, options: .initial) { [moteur] coordinateur, _ in
            moteur.tourner(coordinateur.videoRotationAngleForHorizonLevelCapture)
        }]
    }

    private func sessionChangee(_ nom: Notification.Name, _ raison: AVCaptureSession.InterruptionReason?) {
        switch nom {
        case AVCaptureSession.wasInterruptedNotification:
            interrompre()
            // Quitter l'app interrompt aussi la caméra : rien à en dire, elle repart au retour.
            if raison != .videoDeviceNotAvailableInBackground { etat = .interrompue }
        case AVCaptureSession.interruptionEndedNotification:
            if etat == .interrompue { etat = .prete }
        default:
            // Créer l'aperçu suffit à lever une erreur là où la caméra n'est pas encore permise.
            guard lancee else { return }
            Task { await lancer(avecSon: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized) }
        }
    }

    // MARK: Gestes

    func appuyer() {
        guard etat == .prete, !eclairage else { return }
        guard assezDePlace else {
            journal.message = Message(titre: "Plus de place", texte: ErreurMontage.plusDePlace.localizedDescription)
            mesurerLaPlace()
            return
        }
        executer(geste.appuyer(a: ProcessInfo.processInfo.systemUptime))
    }

    func relacher() { executer(geste.relacher(a: ProcessInfo.processInfo.systemUptime)) }

    /// Pour VoiceOver, qui ne peut pas faire un tap court sur le déclencheur.
    func photographier() {
        appuyer()
        relacher()
    }

    /// L'app se ferme ou un appel arrive : un film assez long est gardé.
    func interrompre() { executer(geste.interrompre(a: ProcessInfo.processInfo.systemUptime)) }

    /// `facteur` compte depuis la pose des deux doigts.
    func pincer(_ facteur: Double) { fixerZoom(zoomDepart * facteur) }

    /// `montee` : de combien le doigt posé sur le déclencheur est monté.
    func glisser(_ montee: Double) { if filme { fixerZoom(GesteCapture.zoom(depart: zoomFilm, montee: montee)) } }

    private func fixerZoom(_ voulu: Double) {
        zoom = min(max(voulu, 1), GesteCapture.zoomMax)
        moteur.zoomer(zoom)
    }

    private func executer(_ action: GesteCapture.Action, leve: Bool = true) {
        guard action != .rien else { return }
        limite?.cancel()
        (filmeDepuis, filme) = (nil, false)
        switch action {
        case .rien:
            break
        case .commencerFilm:
            (filmeDepuis, prisLe, zoomFilm) = (Date(), journal.maintenant(), zoom)
            moteur.commencer()
            let duree = journal.options.dureeMaxFilmee * 100
            limite = Task {
                try? await Task.sleep(for: .seconds(GesteCapture.seuil))
                if Task.isCancelled { return }
                filme = true
                if flash { if position == .front { eclairer(true) } else { moteur.torche(true) } }
                try? await Task.sleep(for: .milliseconds(duree) - .seconds(GesteCapture.seuil))
                if !Task.isCancelled { executer(geste.dureeMaxAtteinte(), leve: false) }
            }
        case .jeterFilm:
            moteur.jeter()
        case .prendrePhoto:
            Task { [prisLe] in await enregistrerPhoto(prisLe) }
        case .terminerFilm:
            eclairer(false)
            Task { [prisLe] in await enregistrerFilm(prisLe, leve: leve) }
        }
    }

    private func enregistrerPhoto(_ prisLe: Date) async {
        await enregistrer("Photo") { [self] id in
            let flash = self.flash
            async let capture = photographier(flash: flash)
            // Avec le flash, l'image d'avant la photo serait sombre : on montrera la vraie.
            if !flash { montrer(await figer(), id, eclair: true) }
            let brute = try await capture
            let qualite = journal.options.qualitePhoto
            // Hors de l'écran principal : occupé, il manquerait un tap très bref.
            let adresses = journal.adresses
            let fichier = try await Task.detached {
                let (donnees, suffixe) = try compresser(brute, qualite)
                let fichier = adresses(suffixe)
                try donnees.write(to: fichier)
                return fichier
            }.value
            if flash { montrer(await Vignettes.image(fichier, video: false, cote: 1280), id, eclair: true) }
            try ranger(fichier, .photo, prisLe, id)
        }
    }

    private func enregistrerFilm(_ prisLe: Date, leve: Bool) async {
        await enregistrer("Vidéo") { [self] id in
            defer {
                geste.filmEcrit()
                moteur.torche(false)
                fixerZoom(zoomFilm)
            }
            async let film = moteur.terminer(leve: leve)
            montrer(await figer(), id, eclair: false)
            let (fichier, dureeMs) = try await film
            try ranger(fichier, .video(dureeMs: dureeMs), prisLe, id)
        }
    }

    private func ranger(_ fichier: URL, _ genre: Souvenir.Genre, _ prisLe: Date, _ id: UUID) throws {
        try journal.ajouter(fichier, genre: genre, prisLe: prisLe)
        if prise?.id == id { prise?.ajoutee = true }
    }

    private func photographier(flash: Bool) async throws -> Data {
        let parEcran = flash && position == .front
        if parEcran {
            eclairer(true)
            // Le temps que la caméra s'habitue à cette lumière.
            try? await Task.sleep(for: .milliseconds(400))
        }
        defer { if parEcran { eclairer(false) } }
        #if DEBUG
        if fausse == "photo" { return Demo.imageCamera.jpegData(compressionQuality: 0.9)! }
        #endif
        return try await moteur.photographier(angle: orientation?.videoRotationAngleForHorizonLevelCapture ?? 90, flash: flash && !parEcran)
    }

    private func figer() async -> UIImage? {
        #if DEBUG
        if fausse != nil { return Demo.imageCamera }
        #endif
        return await moteur.figer(miroir: position == .front)
    }

    /// N'annonce un souvenir qu'une fois son fichier à sa place.
    private func enregistrer(_ quoi: String, _ corps: @escaping @MainActor @Sendable (UUID) async throws -> Void) async {
        let id = UUID()
        do {
            try await enArrierePlan { try await corps(id) }
            UIAccessibility.post(notification: .announcement, argument: "\(quoi) enregistrée")
            mesurerLaPlace()
            await envoler(id)
        } catch {
            if prise?.id == id { prise = nil }
            journal.message = Message(titre: "\(quoi) non enregistrée", texte: error.localizedDescription)
            mesurerLaPlace()
        }
    }

    // MARK: Retour visuel

    private func montrer(_ image: UIImage?, _ id: UUID, eclair: Bool) {
        if let image { prise = Prise(id: id, image: image, eclair: eclair) }
    }

    /// Une autre prise a pu remplacer celle-ci entre-temps : on ne touche alors à rien.
    private func envoler(_ id: UUID) async {
        guard let figee = prise, figee.id == id else { return }
        // Le temps de voir l'éclair, même si l'écriture a été immédiate.
        try? await Task.sleep(until: figee.depuis + .milliseconds(250), clock: .continuous)
        guard prise?.id == id else { return }
        prise?.enregistree = true
        try? await Task.sleep(for: .seconds(Self.envol))
        if prise?.id == id { prise = nil }
    }

    private func eclairer(_ allume: Bool) {
        guard allume != eclairage else { return }
        eclairage = allume
        if allume { luminosite = UIScreen.main.brightness }
        UIScreen.main.brightness = allume ? 1 : luminosite
    }

    /// Mesurée d'avance : iOS peut mettre du temps à répondre, et un appui ne doit pas attendre.
    private func mesurerLaPlace() {
        Task {
            let libre = await Task.detached {
                try? URL.applicationSupportDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
            }.value
            assezDePlace = (libre ?? .max) > 100_000_000
        }
    }
}
