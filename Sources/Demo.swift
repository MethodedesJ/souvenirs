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
}
#endif
