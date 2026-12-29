import AVFoundation
import CoreImage
import ImageIO

enum ErreurMontage: LocalizedError {
    case aucunSouvenir, aucunLisible, plusDePlace, interrompu

    var errorDescription: String? {
        switch self {
        case .aucunSouvenir: "Coche au moins un souvenir."
        case .aucunLisible: "Aucun des souvenirs cochés n'a pu être lu."
        case .plusDePlace: "Plus assez de place sur ton iPhone. Libère de l'espace pour continuer."
        case .interrompu: "La création a été interrompue. Tes souvenirs sont intacts, relance-la."
        }
    }
}

/// Crée la vidéo d'un mois, image par image. Les souvenirs ne sont jamais modifiés.
struct Montage {
    let souvenirs: [Souvenir]
    let options: Options

    /// Le simulateur n'encode pas toujours en HEVC.
    #if targetEnvironment(simulator)
    static let codec = AVVideoCodecType.h264
    #else
    static let codec = AVVideoCodecType.hevc
    #endif

    private struct Clip { let actif: AVURLAsset, image: AVAssetTrack, son: AVAssetTrack?, plageSon: CMTimeRange, redresse: CGAffineTransform }
    private struct Etape { let souvenir: Souvenir, images: Int, vitesse: Double, clip: Clip? }

    private var ips: Int { options.imagesParSeconde }

    /// Rend les souvenirs illisibles, absents de la vidéo. Un échec laisse la vidéo précédente intacte.
    func creer(vers sortie: URL, temporaire: URL, progression: @escaping @Sendable (Double) -> Void) async throws -> [Souvenir] {
        guard !souvenirs.isEmpty else { throw ErreurMontage.aucunSouvenir }
        var etapes: [Etape] = [], ignores: [Souvenir] = []
        for souvenir in souvenirs {
            if let etape = await ouvrir(souvenir) { etapes.append(etape) } else { ignores.append(souvenir) }
        }
        guard !etapes.isEmpty else { throw ErreurMontage.aucunLisible }

        let taille = options.tailleFinale
        let ecrivain = try AVAssetWriter(outputURL: temporaire, fileType: .mp4)
        ecrivain.shouldOptimizeForNetworkUse = true
        let image = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: Montage.codec, AVVideoWidthKey: taille.width, AVVideoHeightKey: taille.height,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: debit(largeur: Int(taille.width), hauteur: Int(taille.height), ips: ips, compression: .moyenne),
                AVVideoExpectedSourceFrameRateKey: ips,
            ],
        ])
        let adaptateur = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: image, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: taille.width, kCVPixelBufferHeightKey as String: taille.height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        ])
        ecrivain.add(image)
        let son = options.sonGarde ? AVAssetWriterInput(mediaType: .audio, outputSettings: Son.aac) : nil
        if let son { ecrivain.add(son) }

        do {
            guard ecrivain.startWriting() else { throw ecrivain.error ?? ErreurMontage.interrompu }
            ecrivain.startSession(atSourceTime: .zero)
            let plan = etapes
            // Deux tâches : en série, l'écrivain se bloquerait en attendant l'autre piste.
            ignores += try await withThrowingTaskGroup(of: [Souvenir].self) { groupe in
                groupe.addTask { try await ecrireImages(plan, image, adaptateur, ecrivain, progression) }
                if let son { groupe.addTask { try await ecrireSon(plan, son, ecrivain); return [] } }
                var illisibles: [Souvenir] = []
                for try await liste in groupe { illisibles += liste }
                return illisibles
            }
            ecrivain.endSession(atSourceTime: CMTime(value: CMTimeValue(plan.reduce(0) { $0 + $1.images }), timescale: CMTimeScale(ips)))
            await ecrivain.finishWriting()
            guard ecrivain.status == .completed else { throw ecrivain.error ?? ErreurMontage.interrompu }
            try Task.checkCancellation()
            // `rename` remplace d'un coup : l'ancienne vidéo ou la nouvelle, jamais un reste.
            guard rename(temporaire.path, sortie.path) == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        } catch {
            if ecrivain.status == .writing { ecrivain.cancelWriting() }
            try? FileManager.default.removeItem(at: temporaire)
            throw traduire(error)
        }
        return ignores
    }

    private func ouvrir(_ souvenir: Souvenir) async -> Etape? {
        let images = max(1, Int((Double(dureeMs(souvenir, options) * ips) / 1000).rounded()))
        let vitesse = acceleration(souvenir, options)
        guard souvenir.estVideo else {
            guard let source = CGImageSourceCreateWithURL(souvenir.fichier as CFURL, nil),
                  let infos = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  infos[kCGImagePropertyPixelWidth] != nil else { return nil }
            return Etape(souvenir: souvenir, images: images, vitesse: vitesse, clip: nil)
        }
        let actif = AVURLAsset(url: souvenir.fichier)
        guard let piste = try? await actif.loadTracks(withMediaType: .video).first,
              let redresse = try? await piste.load(.preferredTransform) else { return nil }
        let son = try? await actif.loadTracks(withMediaType: .audio).first
        let plageSon = try? await son?.load(.timeRange)
        return Etape(souvenir: souvenir, images: images, vitesse: vitesse,
                     clip: Clip(actif: actif, image: piste, son: son, plageSon: plageSon ?? .zero, redresse: redresse))
    }

    // MARK: Image

    private func ecrireImages(_ etapes: [Etape], _ entree: AVAssetWriterInput, _ adaptateur: AVAssetWriterInputPixelBufferAdaptor,
                              _ ecrivain: AVAssetWriter, _ progression: (Double) -> Void) async throws -> [Souvenir] {
        let contexte = CIContext(options: [.cacheIntermediates: false])
        let taille = options.tailleFinale
        let total = etapes.reduce(0) { $0 + $1.images }
        var illisibles: [Souvenir] = [], numero = 0, pourcent = 0

        for etape in etapes {
            let date = options.dateAffichee ? imageDate(etape.souvenir.jour.dateLongue, petitCote: min(taille.width, taille.height)) : nil
            let lecteur = etape.clip.flatMap { try? LecteurImages($0.actif, $0.image) }
            var tampon: CVPixelBuffer?
            for i in 0..<etape.images {
                try await attendre(entree, ecrivain)
                try autoreleasepool {
                    var nouvelle: CIImage?
                    if let clip = etape.clip {
                        // Une demi-image de tolérance : les heures d'un vrai clip ne tombent jamais juste.
                        let heure = CMTime(seconds: (Double(i) + 0.5) * etape.vitesse / Double(ips), preferredTimescale: 90_000)
                        nouvelle = lecteur?.image(a: heure).map { redresser(CIImage(cvPixelBuffer: $0), clip.redresse) }
                    } else if i == 0 {
                        nouvelle = CIImage(contentsOf: etape.souvenir.fichier, options: [.applyOrientationProperty: true])
                    }
                    if nouvelle == nil, tampon == nil { illisibles.append(etape.souvenir) }
                    if let nouvelle = nouvelle ?? (tampon == nil ? CIImage(color: .black).cropped(to: CGRect(origin: .zero, size: taille)) : nil) {
                        var image = placer(nouvelle, dans: taille, options.cadrage, options.ajustements)
                        if let date { image = date.composited(over: image) }
                        tampon = try rendre(image, contexte, adaptateur)
                    }
                    guard adaptateur.append(tampon!, withPresentationTime: CMTime(value: CMTimeValue(numero), timescale: CMTimeScale(ips))) else {
                        throw ecrivain.error ?? ErreurMontage.interrompu
                    }
                }
                numero += 1
                if numero * 100 / total > pourcent {
                    pourcent = numero * 100 / total
                    progression(Double(pourcent) / 100)
                }
            }
        }
        entree.markAsFinished()
        return illisibles
    }

    private func rendre(_ image: CIImage, _ contexte: CIContext, _ adaptateur: AVAssetWriterInputPixelBufferAdaptor) throws -> CVPixelBuffer {
        var tampon: CVPixelBuffer?
        guard let reserve = adaptateur.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, reserve, &tampon) == kCVReturnSuccess, let tampon else {
            throw ErreurMontage.interrompu
        }
        contexte.render(image, to: tampon, bounds: CGRect(origin: .zero, size: options.tailleFinale), colorSpace: CGColorSpace(name: CGColorSpace.itur_709))
        return tampon
    }

    // MARK: Son

    private func ecrireSon(_ etapes: [Etape], _ entree: AVAssetWriterInput, _ ecrivain: AVAssetWriter) async throws {
        var position = 0
        for etape in etapes {
            var echantillons = [Int16](repeating: 0, count: etape.images * Son.cadence / ips * 2)
            // Un son illisible laisse du silence : l'image vaut mieux que rien.
            if let clip = etape.clip, let piste = clip.son { try? lire(piste, clip.plageSon, etape.vitesse, dans: &echantillons) }
            for debut in stride(from: 0, to: echantillons.count, by: 8820) {
                try await attendre(entree, ecrivain)
                let morceau = echantillons[debut..<min(debut + 8820, echantillons.count)]
                guard entree.append(try Son.tampon(morceau, a: position)) else { throw ecrivain.error ?? ErreurMontage.interrompu }
                position += morceau.count / 2
            }
        }
        entree.markAsFinished()
    }

    private func lire(_ son: AVAssetTrack, _ plage: CMTimeRange, _ vitesse: Double, dans echantillons: inout [Int16]) throws {
        let voulu = CMTime(seconds: Double(echantillons.count / 2) * vitesse / Double(Son.cadence), preferredTimescale: 90_000)
        let filme = CMTimeRange(start: .zero, duration: voulu).intersection(plage)
        let composition = AVMutableComposition()
        guard !filme.isEmpty, let piste = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { return }
        try piste.insertTimeRange(filme, of: son, at: filme.start)
        if vitesse != 1 {
            piste.scaleTimeRange(CMTimeRange(start: .zero, end: filme.end),
                                 toDuration: CMTimeMultiplyByFloat64(filme.end, multiplier: 1 / vitesse))
        }
        let lecteur = try AVAssetReader(asset: composition)
        let sortie = AVAssetReaderAudioMixOutput(audioTracks: [piste], audioSettings: Son.pcm)
        // Garde la hauteur des voix quand le clip est accéléré.
        sortie.audioTimePitchAlgorithm = .spectral
        lecteur.add(sortie)
        guard lecteur.startReading() else { return }
        while let tampon = sortie.copyNextSampleBuffer() {
            let debut = Int((tampon.presentationTimeStamp.seconds * Double(Son.cadence)).rounded()) * 4
            guard let bloc = CMSampleBufferGetDataBuffer(tampon), debut >= 0 else { continue }
            echantillons.withUnsafeMutableBytes { octets in
                let place = min(CMBlockBufferGetDataLength(bloc), octets.count - debut)
                guard place > 0 else { return }
                CMBlockBufferCopyDataBytes(bloc, atOffset: 0, dataLength: place, destination: octets.baseAddress! + debut)
            }
        }
    }

    // MARK: Écrivain

    private func attendre(_ entree: AVAssetWriterInput, _ ecrivain: AVAssetWriter) async throws {
        try Task.checkCancellation()
        while !entree.isReadyForMoreMediaData {
            guard ecrivain.status == .writing else { throw ecrivain.error ?? ErreurMontage.interrompu }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    private func traduire(_ erreur: Error) -> Error {
        if erreur is CancellationError { return ErreurMontage.interrompu }
        switch (erreur as? AVError)?.code {
        case .diskFull: return ErreurMontage.plusDePlace
        case .operationInterrupted: return ErreurMontage.interrompu
        default: return (erreur as? POSIXError)?.code == .ENOSPC ? ErreurMontage.plusDePlace : erreur
        }
    }
}

/// Lit un clip vers l'avant, une image décodée à la fois.
private final class LecteurImages {
    private let lecteur: AVAssetReader
    private let sortie: AVAssetReaderTrackOutput
    private var suivante: CMSampleBuffer?
    private var debut = true

    init(_ actif: AVAsset, _ piste: AVAssetTrack) throws {
        lecteur = try AVAssetReader(asset: actif)
        sortie = AVAssetReaderTrackOutput(track: piste, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
        ])
        sortie.alwaysCopiesSampleData = false
        lecteur.add(sortie)
        if lecteur.startReading() { suivante = sortie.copyNextSampleBuffer() }
    }

    /// La dernière image filmée jusqu'à `heure`, ou `nil` si c'est encore la même.
    func image(a heure: CMTime) -> CVPixelBuffer? {
        var retenue: CVPixelBuffer?
        while let tampon = suivante, debut || tampon.presentationTimeStamp <= heure {
            retenue = CMSampleBufferGetImageBuffer(tampon) ?? retenue
            debut = false
            suivante = sortie.copyNextSampleBuffer()
        }
        return retenue
    }

    deinit { lecteur.cancelReading() }
}
