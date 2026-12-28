import AVFoundation

struct Filmable: Hashable { let qualite: QualiteVideo, ips: Int }

/// La session de caméra, entièrement sur sa propre file. `Camera` lui parle depuis l'écran.
final class Moteur: NSObject, @unchecked Sendable {
    let session = AVCaptureSession()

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

    init(adresse: @escaping @Sendable () -> URL) {
        self.adresse = adresse
        super.init()
        images.setSampleBufferDelegate(self, queue: file)
        images.alwaysDiscardsLateVideoFrames = false
        images.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange]
        son.setSampleBufferDelegate(self, queue: file)
    }

    // MARK: Session

    /// Règle la caméra et la met en route. Rend l'appareil utilisé, pour suivre l'orientation du téléphone.
    func demarrer(_ options: Options, _ position: AVCaptureDevice.Position, avecSon: Bool) async throws -> AVCaptureDevice {
        try await surLaFile { [self] in
            self.options = options
            let appareil = try regler(position, avecSon: avecSon)
            if !session.isRunning { session.startRunning() }
            preparer()
            return appareil
        }
    }

    func arreter() {
        file.async { [self] in
            pret?.jeter()
            pret = nil
            if session.isRunning { session.stopRunning() }
        }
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
        try? audio.setActive(true)

        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.automaticallyConfiguresApplicationAudioSession = false
        session.automaticallyConfiguresCaptureDeviceForWideColor = false
        session.sessionPreset = .inputPriority

        if camera?.device != appareil {
            if let camera { session.removeInput(camera) }
            camera = nil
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
        let tailles = format.supportedMaxPhotoDimensions.sorted { $0.width < $1.width }
        return tailles.last { $0.width <= 4032 } ?? tailles.first
    }

    private static func surface(_ format: AVCaptureDevice.Format) -> Int {
        dimensionsPhoto(format).map { Int($0.width) * Int($0.height) } ?? 0
    }

    // MARK: Film

    func commencer() {
        file.async { [self] in
            if pret?.utilisable != true { preparer() }
            (film, adresseFilm) = (pret, adressePrete)
            pret = nil
        }
    }

    func jeter() {
        file.async { [self] in
            film?.jeter()
            film = nil
            preparer()
        }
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
        defer { file.async { [self] in preparer() } }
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

    func photographier(angle: CGFloat) async throws -> Data {
        try await withCheckedThrowingContinuation { suite in
            file.async { [self] in
                // Sans liaison active, `capturePhoto` arrêterait l'app.
                guard session.isRunning, let liaison = photo.connection(with: .video), liaison.isActive, liaison.isEnabled else {
                    return suite.resume(throwing: ErreurCapture.cameraIndisponible)
                }
                if liaison.isVideoRotationAngleSupported(angle) { liaison.videoRotationAngle = angle }
                let reglages = photo.availablePhotoCodecTypes.contains(.hevc)
                    ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc]) : AVCapturePhotoSettings()
                reglages.maxPhotoDimensions = photo.maxPhotoDimensions
                photos[reglages.uniqueID] = suite
                photo.capturePhoto(with: reglages, delegate: self)
            }
        }
    }

    private func rendre(_ id: Int64, _ resultat: Result<Data, Error>) {
        file.async { [self] in photos.removeValue(forKey: id)?.resume(with: resultat) }
    }

    private func surLaFile<T>(_ corps: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { suite in
            file.async { suite.resume(with: Result { try corps() }) }
        }
    }
}

extension Moteur: AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if output === son { film?.recevoirSon(sampleBuffer) } else { film?.recevoirImage(sampleBuffer) }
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
