import AVFoundation
import CoreImage
import UIKit

struct Filmable: Hashable { let qualite: QualiteVideo, ips: Int }

/// La session de caméra, entièrement sur sa propre file. `Camera` lui parle depuis l'écran.
final class Moteur: NSObject, @unchecked Sendable {
    let session: AVCaptureSession
    /// Reliée avant tout démarrage : l'ajouter à une session en route peut arrêter l'app.
    let apercu: AVCaptureVideoPreviewLayer

    private let file = DispatchQueue(label: "souvenirs.camera", qos: .userInteractive)
    private let images = AVCaptureVideoDataOutput()
    private let son = AVCaptureAudioDataOutput()
    private let photo = AVCapturePhotoOutput()
    private let adresse: @Sendable () -> URL

    private var camera: AVCaptureDeviceInput?
    private var micro: AVCaptureDeviceInput?
    private var options = Options()
    private var taille = CGSize.zero
    private var angle: CGFloat = 90
    /// Écrivain déjà ouvert, prêt pour le prochain appui.
    private var pret: Enregistreur?, adressePrete: URL?
    private var film: Enregistreur?, adresseFilm: URL?
    private var photos: [Int64: CheckedContinuation<Data, Error>] = [:]
    private var derniere: CVPixelBuffer?
    private let contexte = CIContext()
    private lazy var attente = Attente { [unowned self] in film != nil || !photos.isEmpty }

    init(adresse: @escaping @Sendable () -> URL) {
        self.adresse = adresse
        let session = AVCaptureSession()
        self.session = session
        apercu = AVCaptureVideoPreviewLayer(session: session)
        apercu.videoGravity = .resizeAspectFill
        super.init()
        images.setSampleBufferDelegate(self, queue: file)
        images.alwaysDiscardsLateVideoFrames = false
        images.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange]
        son.setSampleBufferDelegate(self, queue: file)
    }

    // MARK: Session

    /// Règle la caméra et la met en route. Rend l'appareil utilisé, pour suivre l'orientation du téléphone.
    func demarrer(_ options: Options, _ position: AVCaptureDevice.Position, avecSon: Bool) async throws -> AVCaptureDevice {
        try await withCheckedThrowingContinuation { suite in
            quandLibre { [self] in
                self.options = options
                suite.resume(with: Result {
                    let appareil = try regler(position, avecSon: avecSon)
                    if !session.isRunning { session.startRunning() }
                    return appareil
                })
                preparer()
            }
        }
    }

    func arreter() {
        quandLibre { [self] in
            pret?.jeter()
            (pret, derniere) = (nil, nil)
            if session.isRunning { session.stopRunning() }
        }
    }

    private func quandLibre(_ action: @escaping () -> Void) {
        file.async { [self] in attente.executer(action) }
    }

    func tourner(_ nouvel: CGFloat) {
        file.async { [self] in
            guard nouvel != angle else { return }
            angle = nouvel
            preparer()
        }
    }

    static func filmables(_ position: AVCaptureDevice.Position) -> [Filmable] {
        guard let appareil = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) else { return [] }
        return QualiteVideo.allCases.flatMap { qualite in
            [30, 60].map { Filmable(qualite: qualite, ips: $0) }.filter { format(appareil, $0) != nil }
        }
    }

    private func regler(_ position: AVCaptureDevice.Position, avecSon: Bool) throws -> AVCaptureDevice {
        guard let appareil = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) else { throw ErreurCapture.cameraIndisponible }
        // La musique en cours continue. Le haut-parleur, sinon les clips se liraient dans l'écouteur.
        let audio = AVAudioSession.sharedInstance()
        try? audio.setCategory(.playAndRecord, mode: .videoRecording, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        // Sans cela, iOS coupe les vibrations dès que le micro sert.
        try? audio.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try? audio.setActive(true)

        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.automaticallyConfiguresApplicationAudioSession = false
        session.automaticallyConfiguresCaptureDeviceForWideColor = false
        session.sessionPreset = .inputPriority

        if camera?.device != appareil {
            if let camera { session.removeInput(camera) }
            (camera, derniere) = (nil, nil)
            let entree = try AVCaptureDeviceInput(device: appareil)
            guard session.canAddInput(entree) else { throw ErreurCapture.cameraIndisponible }
            session.addInput(entree)
            camera = entree
        }
        if avecSon, micro == nil, let appareilSon = AVCaptureDevice.default(for: .audio),
           let entree = try? AVCaptureDeviceInput(device: appareilSon), session.canAddInput(entree) {
            session.addInput(entree)
            micro = entree
        }
        for sortie in [images, son, photo] as [AVCaptureOutput] where !session.outputs.contains(sortie) && session.canAddOutput(sortie) {
            session.addOutput(sortie)
        }

        let voulues = Self.replis(options)
        guard let (filmable, format) = voulues.lazy.compactMap({ f in Self.format(appareil, f).map { (f, $0) } }).first else {
            throw ErreurCapture.cameraIndisponible
        }
        try appareil.lockForConfiguration()
        if appareil.activeFormat != format { appareil.activeFormat = format }
        let cadence = CMTime(value: 1, timescale: CMTimeScale(filmable.ips))
        appareil.activeVideoMinFrameDuration = cadence
        appareil.activeVideoMaxFrameDuration = cadence
        appareil.unlockForConfiguration()

        options.imagesParSeconde = filmable.ips
        let dimensions = format.formatDescription.dimensions
        taille = CGSize(width: Int(dimensions.width), height: Int(dimensions.height))
        if let plusGrande = Self.dimensionsPhoto(format) { photo.maxPhotoDimensions = plusGrande }
        // Comme l'appareil photo d'Apple : l'aperçu avant est en miroir, l'image gardée ne l'est pas.
        for sortie in [images, photo] as [AVCaptureOutput] {
            guard let liaison = sortie.connection(with: .video), liaison.isVideoMirroringSupported else { continue }
            liaison.automaticallyAdjustsVideoMirroring = false
            liaison.isVideoMirrored = false
        }
        return appareil
    }

    /// Le réglage demandé, puis les plus proches en dessous.
    private static func replis(_ o: Options) -> [Filmable] {
        QualiteVideo.allCases.filter { $0.rawValue <= o.qualiteVideo.rawValue }.reversed().flatMap { qualite in
            [60, 30].filter { $0 <= o.imagesParSeconde }.map { Filmable(qualite: qualite, ips: $0) }
        }
    }

    /// Sans HDR, en 16/9, avec la plus grande photo possible : photos et clips ont alors le même cadre.
    private static func format(_ appareil: AVCaptureDevice, _ f: Filmable) -> AVCaptureDevice.Format? {
        appareil.formats.filter { format in
            let d = format.formatDescription.dimensions
            return format.formatDescription.mediaSubType.rawValue == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
                && Int(d.height) == f.qualite.rawValue && Int(d.width) * 9 == Int(d.height) * 16
                && format.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= Double(f.ips) && Double(f.ips) <= $0.maxFrameRate }
        }.max { surface($0) < surface($1) }
    }

    /// Douze millions de points au plus : au-delà, l'iPhone met trop longtemps à enregistrer pour un simple tap.
    private static func dimensionsPhoto(_ format: AVCaptureDevice.Format) -> CMVideoDimensions? {
        dimensionsPhoto(format.supportedMaxPhotoDimensions)
    }

    static func dimensionsPhoto(_ possibles: [CMVideoDimensions]) -> CMVideoDimensions? {
        let tailles = possibles.sorted { points($0) < points($1) }
        return tailles.last { points($0) <= 12_600_000 } ?? tailles.first
    }

    private static func points(_ d: CMVideoDimensions) -> Int { Int(d.width) * Int(d.height) }

    private static func surface(_ format: AVCaptureDevice.Format) -> Int {
        dimensionsPhoto(format).map(points) ?? 0
    }

    // MARK: Zoom et lumière

    func zoomer(_ facteur: Double) {
        surAppareil { $0.videoZoomFactor = min(max(CGFloat(facteur), $0.minAvailableVideoZoomFactor), $0.maxAvailableVideoZoomFactor) }
    }

    func torche(_ allumee: Bool) {
        surAppareil { if $0.isTorchModeSupported(.on) { $0.torchMode = allumee ? .on : .off } }
    }

    private func surAppareil(_ action: @escaping (AVCaptureDevice) -> Void) {
        file.async { [self] in
            guard let appareil = camera?.device, (try? appareil.lockForConfiguration()) != nil else { return }
            action(appareil)
            appareil.unlockForConfiguration()
        }
    }

    // MARK: Film

    func commencer() {
        file.async { [self] in
            if pret?.utilisable != true { preparer() }
            (film, adresseFilm) = (pret, adressePrete)
            pret = nil
        }
    }

    func jeter() { file.async { [self] in jeterFilm() } }

    private func jeterFilm() {
        film?.jeter()
        film = nil
        preparer()
        attente.reprendre()
    }

    /// Attend les dernières images et le dernier son, encore en route, puis ferme le fichier.
    /// `leve` : le doigt s'est levé avant la durée max, le clip s'arrête à cet instant.
    func terminer(leve: Bool) async throws -> (fichier: URL, dureeMs: Int) {
        let (enCours, fichier): (Enregistreur, URL) = try await surLaFile { [self] in
            guard let film, let adresseFilm else { throw ErreurCapture.cameraIndisponible }
            if leve { film.finir(a: (session.synchronizationClock ?? CMClockGetHostTimeClock()).time) }
            return (film, adresseFilm)
        }
        for _ in 0..<10 where try await !surLaFile({ enCours.complet }) { try? await Task.sleep(for: .milliseconds(50)) }
        try? await Task.sleep(for: .milliseconds(100))
        try await surLaFile { [self] in film = nil }
        defer {
            file.async { [self] in
                preparer()
                attente.reprendre()
            }
        }
        return (fichier, try await enCours.terminer())
    }

    private func preparer() {
        pret?.jeter()
        (pret, adressePrete) = (nil, nil)
        guard session.isRunning, taille != .zero else { return }
        let vers = adresse()
        pret = try? Enregistreur(vers: vers, taille: taille, options: options, angle: angle, codec: Montage.codec)
        adressePrete = vers
    }

    // MARK: Photo

    /// Prend la photo d'un tap, puis jette le début de film qui l'accompagnait.
    func photographier(angle: CGFloat, flash: Bool) async throws -> Data {
        try await withCheckedThrowingContinuation { suite in
            file.async { [self] in
                defer { jeterFilm() }
                // Sans liaison active, `capturePhoto` arrêterait l'app.
                guard session.isRunning, let liaison = photo.connection(with: .video), liaison.isActive, liaison.isEnabled else {
                    return suite.resume(throwing: ErreurCapture.cameraIndisponible)
                }
                if liaison.isVideoRotationAngleSupported(angle) { liaison.videoRotationAngle = angle }
                let reglages = photo.availablePhotoCodecTypes.contains(.hevc)
                    ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc]) : AVCapturePhotoSettings()
                reglages.maxPhotoDimensions = photo.maxPhotoDimensions
                if flash, photo.supportedFlashModes.contains(.on) { reglages.flashMode = .on }
                photos[reglages.uniqueID] = suite
                photo.capturePhoto(with: reglages, delegate: self)
            }
        }
    }

    /// La dernière image reçue, telle qu'elle est à l'écran, à montrer figée pendant l'enregistrement.
    func figer(miroir: Bool) async -> UIImage? {
        guard let tampon = try? await surLaFile({ self.derniere }) else { return nil }
        let entiere = CIImage(cvPixelBuffer: tampon)
        let echelle = min(1, 1280 / max(entiere.extent.width, entiere.extent.height))
        let image = entiere.transformed(by: CGAffineTransform(scaleX: echelle, y: echelle))
        // L'écran reste vertical, le capteur est couché.
        return contexte.createCGImage(image, from: image.extent).map { UIImage(cgImage: $0, scale: 1, orientation: miroir ? .leftMirrored : .right) }
    }

    private func rendre(_ id: Int64, _ resultat: Result<Data, Error>) {
        file.async { [self] in
            photos.removeValue(forKey: id)?.resume(with: resultat)
            attente.reprendre()
        }
    }

    private func surLaFile<T>(_ corps: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { suite in
            file.async { suite.resume(with: Result { try corps() }) }
        }
    }
}

extension Moteur: AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard output !== son else { film?.recevoirSon(sampleBuffer); return }
        film?.recevoirImage(sampleBuffer)
        derniere = CMSampleBufferGetImageBuffer(sampleBuffer)
    }
}

extension Moteur: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let donnees = photo.fileDataRepresentation(), error == nil {
            rendre(photo.resolvedSettings.uniqueID, .success(donnees))
        } else {
            rendre(photo.resolvedSettings.uniqueID, .failure(error ?? ErreurCapture.aucuneImage))
        }
    }

    /// Dernier appel d'une prise : si aucune image n'est venue, l'attente se termine quand même.
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        rendre(resolvedSettings.uniqueID, .failure(error ?? ErreurCapture.aucuneImage))
    }
}
