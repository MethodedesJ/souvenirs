import AVFoundation

enum ErreurCapture: LocalizedError {
    case aucuneImage, cameraIndisponible

    var errorDescription: String? {
        switch self {
        case .aucuneImage: "La caméra n'a envoyé aucune image. Réessaie."
        case .cameraIndisponible: "La caméra n'est pas disponible. Ferme l'app et rouvre-la."
        }
    }
}

/// Écrit un clip. Prêt avant l'appui : la première image reçue est la première du clip.
/// Toutes les méthodes s'appellent depuis une seule file.
final class Enregistreur {
    private let ecrivain: AVAssetWriter
    private let images: AVAssetWriterInput
    private let son: AVAssetWriterInput
    private let uneImage: CMTime
    private let dureeMax: CMTime
    private var debut: CMTime?
    private var derniere = CMTime.zero
    private var limite = CMTime.positiveInfinity
    /// Une image d'après la fin est arrivée : il n'en manque plus aucune.
    private(set) var complet = false

    /// `angle` est la rotation, dans le sens des aiguilles, qui redresse l'image de la caméra.
    init(vers: URL, taille: CGSize, options: Options, angle: CGFloat, codec: AVVideoCodecType) throws {
        ecrivain = try AVAssetWriter(outputURL: vers, fileType: .mov)
        images = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: codec, AVVideoWidthKey: taille.width, AVVideoHeightKey: taille.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: debit(largeur: Int(taille.width), hauteur: Int(taille.height),
                                                ips: options.imagesParSeconde, compression: options.compression),
                AVVideoExpectedSourceFrameRateKey: options.imagesParSeconde,
            ],
        ])
        son = AVAssetWriterInput(mediaType: .audio, outputSettings: Son.aac)
        uneImage = CMTime(value: 1, timescale: CMTimeScale(options.imagesParSeconde))
        dureeMax = CMTime(value: CMTimeValue(options.dureeMaxFilmee), timescale: 10)
        images.transform = Self.redresser(taille, angle)
        for entree in [images, son] {
            entree.expectsMediaDataInRealTime = true
            ecrivain.add(entree)
        }
        guard ecrivain.startWriting() else { throw ecrivain.error ?? ErreurCapture.cameraIndisponible }
    }

    var utilisable: Bool { ecrivain.status == .writing }

    /// Le doigt s'est levé à cette heure. Les images d'avant, encore en route, sont gardées.
    func finir(a heure: CMTime) { limite = min(limite, heure) }

    func recevoirImage(_ s: CMSampleBuffer) {
        guard utilisable else { return }
        let heure = s.presentationTimeStamp
        if debut == nil {
            debut = heure
            limite = min(limite, heure + dureeMax)
            ecrivain.startSession(atSourceTime: heure)
        }
        // Une demi-image de marge : les heures de la caméra ne tombent jamais juste.
        guard heure + CMTimeMultiplyByRatio(uneImage, multiplier: 1, divisor: 2) < limite else {
            complet = true
            return
        }
        if images.isReadyForMoreMediaData, images.append(s) { derniere = heure }
    }

    func recevoirSon(_ s: CMSampleBuffer) {
        guard utilisable, let debut, son.isReadyForMoreMediaData else { return }
        let heure = s.presentationTimeStamp
        if heure + s.duration > debut, heure < limite { son.append(s) }
    }

    /// Rend la durée du clip en millisecondes.
    func terminer() async throws -> Int {
        guard utilisable, let debut, derniere >= debut else {
            let erreur = ecrivain.error ?? ErreurCapture.aucuneImage
            jeter()
            throw erreur
        }
        let fin = derniere + uneImage
        images.markAsFinished()
        son.markAsFinished()
        ecrivain.endSession(atSourceTime: fin)
        await ecrivain.finishWriting()
        guard ecrivain.status == .completed else { throw ecrivain.error ?? ErreurCapture.aucuneImage }
        return Int(((fin - debut).seconds * 1000).rounded())
    }

    func jeter() {
        if ecrivain.status == .writing { ecrivain.cancelWriting() }
        try? FileManager.default.removeItem(at: ecrivain.outputURL)
    }

    private static func redresser(_ taille: CGSize, _ angle: CGFloat) -> CGAffineTransform {
        // Quarts de tour exacts : un cosinus arrondi laisserait un liseré.
        switch Int(angle.rounded()) % 360 {
        case 90: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: taille.height, ty: 0)
        case 180: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: taille.width, ty: taille.height)
        case 270: CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: taille.width)
        default: .identity
        }
    }
}
