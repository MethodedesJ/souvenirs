#if DEBUG
import AVFoundation
import UIKit

/// Faux médias, pour les tests et les captures d'écran. Le dépôt ne contient ainsi aucune image réelle.
enum Demo {
    /// Dessine une image. Le nombre va de 0 à 1 pendant un clip, il vaut 0 pour une photo.
    typealias Dessin = (CGContext, CGSize, Double) -> Void

    static func couleurs(_ haut: UIColor, _ bas: UIColor) -> Dessin {
        { ctx, taille, _ in
            ctx.setFillColor(haut.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: taille.width, height: taille.height / 2))
            ctx.setFillColor(bas.cgColor)
            ctx.fill(CGRect(x: 0, y: taille.height / 2, width: taille.width, height: taille.height / 2))
        }
    }

    static func photo(taille: CGSize, vers: URL, _ dessin: Dessin) throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: taille, format: format).image { dessin($0.cgContext, taille, 0) }
        try image.jpegData(compressionQuality: 0.9)!.write(to: vers)
    }

    /// `taille` est celle de l'image droite. `tourne` range les pixels couchés, comme un iPhone tenu debout.
    static func clip(taille: CGSize, dureeMs: Int, son: Bool = false, tourne: Bool = false, vers: URL, _ dessin: Dessin) async throws {
        let rangee = tourne ? CGSize(width: taille.height, height: taille.width) : taille
        let redresse = tourne ? CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: rangee.height, ty: 0) : .identity
        let ecrivain = try AVAssetWriter(outputURL: vers, fileType: .mov)
        let image = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: rangee.width, AVVideoHeightKey: rangee.height,
        ])
        image.transform = redresse
        let adaptateur = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: image, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: rangee.width, kCVPixelBufferHeightKey as String: rangee.height,
        ])
        let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: Son.aac)
        // Sans cela, l'image attend parfois le son, qui attend l'image.
        (image.expectsMediaDataInRealTime, audio.expectsMediaDataInRealTime) = (true, true)
        ecrivain.add(image)
        if son { ecrivain.add(audio) }
        guard ecrivain.startWriting() else { throw ecrivain.error! }
        ecrivain.startSession(atSourceTime: .zero)

        let images = dureeMs * 30 / 1000, parImage = Son.cadence / 30
        for i in 0..<images {
            while !image.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
            var cree: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptateur.pixelBufferPool!, &cree)
            let tampon = cree!
            CVPixelBufferLockBaseAddress(tampon, [])
            let ctx = CGContext(data: CVPixelBufferGetBaseAddress(tampon), width: Int(rangee.width), height: Int(rangee.height),
                                bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(tampon), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
            ctx.translateBy(x: 0, y: rangee.height)
            ctx.scaleBy(x: 1, y: -1)
            ctx.concatenate(redresse.inverted())
            dessin(ctx, taille, Double(i) / Double(images))
            CVPixelBufferUnlockBaseAddress(tampon, [])
            adaptateur.append(tampon, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 30))
            guard son else { continue }
            while !audio.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
            let onde = (0..<parImage).flatMap { k -> [Int16] in
                let valeur = Int16(8000 * sin(2 * .pi * 440 * Double(i * parImage + k) / Double(Son.cadence)))
                return [valeur, valeur]
            }
            audio.append(try Son.tampon(onde[...], a: i * parImage))
        }
        image.markAsFinished()
        if son { audio.markAsFinished() }
        ecrivain.endSession(atSourceTime: CMTime(value: CMTimeValue(images), timescale: 30))
        await ecrivain.finishWriting()
        guard ecrivain.status == .completed else { throw ecrivain.error! }
    }

    // MARK: Le mois de la maquette

    /// Lancement avec `-demo neuve` : les souvenirs de la maquette, un lundi 28 décembre 2026. `-demo gardee` reprend ceux du lancement d'avant.
    @MainActor static func journal() async throws -> Journal {
        let racine = URL.applicationSupportDirectory.appending(path: "Demo")
        let neuve = UserDefaults.standard.string(forKey: "demo") == "neuve"
        if neuve {
            try? FileManager.default.removeItem(at: racine)
            UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier!)
        }
        let bibliotheque = try Bibliotheque(racine: racine)
        let soir = Calendar.gregorien.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 18))!
        if neuve {
            for (jour, medias) in [(24, ["p1", "v6", "p3"]), (25, ["v1", "v4", "p0", "p5"]), (27, ["p2"])] {
                for (rang, media) in medias.enumerated() {
                    let video = media.hasPrefix("v")
                    let copie = bibliotheque.temporaire(video ? "mov" : "jpg")
                    try FileManager.default.copyItem(at: try await modele(media), to: copie)
                    let prisLe = soir.addingTimeInterval(Double((jour - 28) * 86400 + rang * 600))
                    _ = try bibliotheque.ajouter(copie, genre: video ? .video(dureeMs: 1000) : .photo, prisLe: prisLe, jour: Jour("2026-12-\(jour)")!)
                }
            }
        }
        let journal = Journal(bibliotheque: bibliotheque, magasin: MagasinOptions(.standard), maintenant: { soir })
        await journal.charger()
        if neuve { journal.basculer(journal.parJour[Jour("2026-12-24")!]![2]) }
        return journal
    }

    /// Fabriqué une fois, puis repris du cache : les tests relancent l'app souvent.
    private static func modele(_ media: String) async throws -> URL {
        let video = media.hasPrefix("v"), scene = Int(media.suffix(1))!
        let fichier = URL.cachesDirectory.appending(path: "demo-\(media).\(video ? "mov" : "jpg")")
        guard !FileManager.default.fileExists(atPath: fichier.path) else { return fichier }
        if video {
            try await clip(taille: CGSize(width: 360, height: 640), dureeMs: 1000, son: true, vers: fichier) { ctx, taille, _ in dessiner(scene, ctx, taille) }
        } else {
            try photo(taille: CGSize(width: 720, height: 1280), vers: fichier) { ctx, taille, _ in dessiner(scene, ctx, taille) }
        }
        return fichier
    }

    /// Les petites scènes de la maquette, dessinées dans un carré de 40 qui remplit l'image.
    static func dessiner(_ scene: Int, _ ctx: CGContext, _ taille: CGSize) {
        func r(_ x: CGFloat, _ y: CGFloat, _ l: CGFloat, _ h: CGFloat, _ couleur: UInt32) {
            ctx.setFillColor(UIColor(hexa: couleur).cgColor)
            ctx.fill(CGRect(x: x, y: y, width: l, height: h))
        }
        func c(_ x: CGFloat, _ y: CGFloat, _ rayon: CGFloat, _ couleur: UInt32) {
            ctx.setFillColor(UIColor(hexa: couleur).cgColor)
            ctx.fillEllipse(in: CGRect(x: x - rayon, y: y - rayon, width: 2 * rayon, height: 2 * rayon))
        }
        func p(_ points: [(CGFloat, CGFloat)], _ couleur: UInt32) {
            ctx.setFillColor(UIColor(hexa: couleur).cgColor)
            ctx.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
            ctx.fillPath()
        }
        let echelle = max(taille.width, taille.height) / 40
        ctx.saveGState()
        ctx.translateBy(x: (taille.width - 40 * echelle) / 2, y: (taille.height - 40 * echelle) / 2)
        ctx.scaleBy(x: echelle, y: echelle)
        switch scene {
        case 0: // plage
            r(0, 0, 40, 40, 0x8FD3E8); c(25, 8, 4, 0xFFF3C4); r(0, 16, 40, 14, 0x1C8FA6); r(0, 21, 40, 2, 0xBFE9EE); r(0, 29, 40, 11, 0xF0D9A8)
        case 1: // repas
            r(0, 0, 40, 40, 0x7A4B2E); c(17, 13, 7, 0xF6F1E7); c(17, 13, 4, 0xD9542B); c(23, 28, 7, 0xF6F1E7); c(23, 28, 4, 0x5E9A3A); c(26, 9, 3, 0xE9B949)
        case 2: // volcan
            r(0, 0, 40, 40, 0xF2B58A); p([(0, 34), (16, 10), (23, 10), (40, 34), (40, 40), (0, 40)], 0x3B3540); p([(17, 10), (22, 10), (25, 24), (21, 33), (19, 21)], 0xE4461F)
        case 3: // gâteau
            r(0, 0, 40, 40, 0xF3C6D3); r(11, 20, 18, 13, 0xFFF6EC); r(11, 20, 18, 4, 0xC2476B)
            for x in [15.0, 19, 23] { r(x, 12, 2, 8, 0x3F7FBF); c(x + 1, 10, 2, 0xF5B52E) }
        case 4: // coucher de soleil
            r(0, 0, 40, 40, 0xF07F4F); c(20, 22, 9, 0xFFD778); r(0, 24, 40, 16, 0x5A3A6E); r(13, 28, 14, 2, 0xFFD778); r(16, 33, 8, 1.5, 0xFFD778)
        case 5: // montagne
            r(0, 0, 40, 40, 0xCFE6EE); p([(0, 30), (12, 11), (22, 26), (30, 16), (40, 30), (40, 40), (0, 40)], 0x2F7D55); r(0, 33, 40, 7, 0x1E5A3E)
        default: // nuit
            r(0, 0, 40, 40, 0x1D2A56); c(26, 11, 4, 0xF5EBC4); r(0, 28, 40, 12, 0x0E1633); r(9, 20, 9, 9, 0x0E1633); r(24, 24, 8, 8, 0x0E1633); r(12, 23, 2, 3, 0xF5C95A); r(27, 27, 2, 3, 0xF5C95A)
        }
        ctx.restoreGState()
    }

    /// Tient lieu d'image de caméra dans les captures d'écran.
    @MainActor static var imageCamera: UIImage {
        let taille = CGSize(width: 720, height: 1280)
        return UIGraphicsImageRenderer(size: taille).image { dessiner(5, $0.cgContext, taille) }
    }
}
#endif
