import AVFoundation
import Observation
import UIKit

/// Ce que l'écran de capture montre et commande.
@MainActor @Observable
final class Camera {
    enum Etat { case demande, refusee, prete, interrompue, absente }

    private(set) var etat = Etat.demande
    /// « Photo enregistrée », « Vidéo enregistrée », le temps de le lire.
    private(set) var avis: String?
    /// Heure du début de l'appui en cours.
    private(set) var filmeDepuis: Date?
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
    private var effacement: Task<Void, Never>?
    private var assezDePlace = true
    private var lancee = false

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
        switch UserDefaults.standard.string(forKey: "camera") {
        case "refusee": etat = .refusee; return
        case "image": etat = .prete; return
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
        guard filmeDepuis == nil else { return }
        position = position == .back ? .front : .back
        Task { await lancer(avecSon: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized) }
    }

    private func lancer(avecSon: Bool) async {
        lancee = true
        do {
            let appareil = try await moteur.demarrer(journal.options, position, avecSon: avecSon)
            if filmables.isEmpty { filmables = Moteur.filmables(.back) }
            suivre(appareil)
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
        guard etat == .prete else { return }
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

    private func executer(_ action: GesteCapture.Action, leve: Bool = true) {
        guard action != .rien else { return }
        let prisLe = filmeDepuis ?? Date()
        limite?.cancel()
        filmeDepuis = nil
        avis = nil
        switch action {
        case .rien:
            break
        case .commencerFilm:
            effacement?.cancel()
            filmeDepuis = Date()
            moteur.commencer()
            let duree = journal.options.dureeMaxFilmee * 100
            limite = Task {
                try? await Task.sleep(for: .seconds(GesteCapture.seuil))
                if Task.isCancelled { return }
                avis = "Ça filme"
                try? await Task.sleep(for: .milliseconds(duree) - .seconds(GesteCapture.seuil))
                if !Task.isCancelled { executer(geste.dureeMaxAtteinte(), leve: false) }
            }
        case .jeterFilm:
            moteur.jeter()
        case .prendrePhoto:
            Task { await enregistrerPhoto(prisLe) }
        case .terminerFilm:
            Task { await enregistrerFilm(prisLe, leve: leve) }
        }
    }

    private func enregistrerPhoto(_ prisLe: Date) async {
        await enregistrer("Photo") { [self] in
            let brute = try await moteur.photographier(angle: orientation?.videoRotationAngleForHorizonLevelCapture ?? 90)
            let qualite = journal.options.qualitePhoto
            // Hors de l'écran principal : occupé, il manquerait un tap très bref.
            let adresses = journal.adresses
            let fichier = try await Task.detached {
                let (donnees, suffixe) = try compresser(brute, qualite)
                let fichier = adresses(suffixe)
                try donnees.write(to: fichier)
                return fichier
            }.value
            try journal.ajouter(fichier, genre: .photo, prisLe: prisLe)
        }
    }

    private func enregistrerFilm(_ prisLe: Date, leve: Bool) async {
        await enregistrer("Vidéo") { [self] in
            defer { geste.filmEcrit() }
            let (fichier, dureeMs) = try await moteur.terminer(leve: leve)
            try journal.ajouter(fichier, genre: .video(dureeMs: dureeMs), prisLe: prisLe)
        }
    }

    /// N'annonce un souvenir qu'une fois son fichier à sa place.
    private func enregistrer(_ quoi: String, _ corps: @escaping @MainActor @Sendable () async throws -> Void) async {
        do {
            try await enArrierePlan(corps)
            annoncer("\(quoi) enregistrée")
        } catch {
            journal.message = Message(titre: "\(quoi) non enregistrée", texte: error.localizedDescription)
        }
        mesurerLaPlace()
    }

    private func annoncer(_ texte: String) {
        avis = texte
        UIAccessibility.post(notification: .announcement, argument: texte)
        effacement?.cancel()
        effacement = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { avis = nil }
        }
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
