import AVFoundation
import ImageIO
import XCTest
@testable import Souvenirs

final class EnregistreurTests: XCTestCase {
    private var fichier: URL!
    /// Comme une vraie caméra, l'horloge ne part pas de zéro.
    private let depart = 5000.0

    override func setUpWithError() throws {
        let dossier = dossierNeuf()
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        fichier = dossier.appending(path: "clip.mov")
    }

    private func enregistreur(angle: CGFloat = 0, options: Options = Options()) throws -> Enregistreur {
        try Enregistreur(vers: fichier, taille: CGSize(width: 640, height: 360), options: options, angle: angle, codec: .h264)
    }

    private func image(_ numero: Int) -> CMSampleBuffer {
        var pixels: CVPixelBuffer?
        CVPixelBufferCreate(nil, 640, 360, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                            [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &pixels)
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: pixels!, formatDescriptionOut: &format)
        var temps = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30),
                                       presentationTimeStamp: CMTime(seconds: depart + Double(numero) / 30, preferredTimescale: 90000),
                                       decodeTimeStamp: .invalid)
        var tampon: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: pixels!, formatDescription: format!,
                                                 sampleTiming: &temps, sampleBufferOut: &tampon)
        return tampon!
    }

    private func son(_ numero: Int) throws -> CMSampleBuffer {
        try Son.tampon([Int16](repeating: 1000, count: 2940)[...], a: Int(depart * 44100) + numero * 1470)
    }

    /// La vraie caméra livre une image toutes les 33 ms : ici, on laisse à l'écrivain le temps de suivre.
    private func filmer(_ e: Enregistreur, _ images: Int, son avecSon: Bool = true) async throws {
        for i in 0..<images {
            if avecSon { e.recevoirSon(try son(i)) }
            e.recevoirImage(image(i))
            try await Task.sleep(for: .milliseconds(15))
        }
    }

    func test_duree_max() async throws {
        let e = try enregistreur()
        try await filmer(e, 45)
        let ms = try await e.terminer()
        XCTAssertEqual(ms, 1000, accuracy: 34)
        let actif = AVURLAsset(url: fichier)
        let duree = try await actif.load(.duration).seconds
        XCTAssertEqual(duree, 1, accuracy: 0.05)
        let sons = try await actif.loadTracks(withMediaType: .audio).count
        XCTAssertEqual(sons, 1)
    }

    func test_relache_avant_la_fin() async throws {
        let e = try enregistreur()
        try await filmer(e, 18)
        let ms = try await e.terminer()
        XCTAssertEqual(ms, 600)
    }

    func test_doigt_leve_pendant_le_film() async throws {
        let e = try enregistreur()
        e.finir(a: CMTime(seconds: depart + 0.5, preferredTimescale: 90000))
        try await filmer(e, 30)
        let ms = try await e.terminer()
        XCTAssertEqual(ms, 500, accuracy: 34)
    }

    func test_sans_son_recu() async throws {
        let e = try enregistreur()
        try await filmer(e, 18, son: false)
        _ = try await e.terminer()
        let lisible = try await AVURLAsset(url: fichier).load(.isPlayable)
        XCTAssertTrue(lisible)
    }

    /// Micro refusé et durée max poussée à fond : l'écrivain ne doit pas attendre un son qui ne viendra jamais.
    func test_trois_secondes_sans_micro() async throws {
        var options = Options()
        options.fixerDureeMaxFilmee(30)
        let e = try enregistreur(options: options)
        try await filmer(e, 95, son: false)
        let ms = try await e.terminer()
        XCTAssertEqual(ms, 3000, accuracy: 34)
        let images = try await compterImages()
        XCTAssertEqual(images, 90, accuracy: 2)
    }

    private func compterImages() async throws -> Int {
        let actif = AVURLAsset(url: fichier)
        let piste = try await actif.loadTracks(withMediaType: .video)[0]
        let lecteur = try AVAssetReader(asset: actif)
        let sortie = AVAssetReaderTrackOutput(track: piste, outputSettings: nil)
        lecteur.add(sortie)
        lecteur.startReading()
        var nombre = 0
        while let tampon = sortie.copyNextSampleBuffer() { nombre += CMSampleBufferGetNumSamples(tampon) }
        return nombre
    }

    func test_tenu_debout() async throws {
        let e = try enregistreur(angle: 90)
        try await filmer(e, 12)
        _ = try await e.terminer()
        let generateur = AVAssetImageGenerator(asset: AVURLAsset(url: fichier))
        generateur.appliesPreferredTrackTransform = true
        let vue = try await generateur.image(at: .zero).image
        XCTAssertEqual([vue.width, vue.height], [360, 640])
    }

    func test_jeter_ne_laisse_rien() async throws {
        let e = try enregistreur()
        try await filmer(e, 10)
        e.jeter()
        XCTAssertFalse(FileManager.default.fileExists(atPath: fichier.path))
    }

    func test_aucune_image() async throws {
        let e = try enregistreur()
        do {
            _ = try await e.terminer()
            XCTFail("aucune erreur")
        } catch {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: fichier.path))
    }

    // MARK: Photos

    /// Une photo couchée dans le fichier et marquée « à tourner », comme celles de l'iPhone : verte en haut une fois droite.
    private func photoTournee() throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let couchee = UIGraphicsImageRenderer(size: CGSize(width: 4032, height: 2268), format: format).image { ctx in
            UIColor.green.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 2016, height: 2268))
            UIColor.red.setFill(); ctx.fill(CGRect(x: 2016, y: 0, width: 2016, height: 2268))
        }
        let donnees = NSMutableData()
        let sortie = try XCTUnwrap(CGImageDestinationCreateWithData(donnees, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(sortie, couchee.cgImage!, [kCGImagePropertyOrientation: 6] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(sortie))
        return donnees as Data
    }

    func test_compression_photo() throws {
        let photo = try photoTournee()
        for (qualite, grandCote) in [(QualitePhoto.legere, 1920.0), (.moyenne, 2560.0)] {
            let (reduite, suffixe) = try compresser(photo, qualite)
            XCTAssertTrue(["heic", "jpg"].contains(suffixe))
            XCTAssertLessThan(reduite.count, photo.count)
            let image = try XCTUnwrap(UIImage(data: reduite))
            XCTAssertEqual(image.size.height * image.scale, grandCote)
            XCTAssertLessThan(image.size.width, image.size.height)
            let haut = CIImage(image: image)!.oriented(CGImagePropertyOrientation.up)
            var pixel = [UInt8](repeating: 0, count: 4)
            CIContext().render(haut, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 100, y: haut.extent.maxY - 100, width: 1, height: 1),
                               format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
            XCTAssertGreaterThan(pixel[1], 200)
            XCTAssertLessThan(pixel[0], 60)
        }
    }

    func test_photo_haute_inchangee() throws {
        let photo = try photoTournee()
        let (gardee, suffixe) = try compresser(photo, .haute)
        XCTAssertEqual(gardee, photo)
        XCTAssertEqual(suffixe, "jpg")
    }

    func test_photo_illisible() {
        XCTAssertThrowsError(try compresser(Data("rien".utf8), .haute))
        XCTAssertThrowsError(try compresser(Data("rien".utf8), .legere))
    }
}
