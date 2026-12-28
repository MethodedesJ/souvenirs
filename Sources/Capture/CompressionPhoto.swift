import Foundation
import ImageIO

/// « Haute » garde le fichier de la caméra. Les autres réduisent, en HEIC quand c'est possible, sinon en JPEG.
func compresser(_ photo: Data, _ qualite: QualitePhoto) throws -> (Data, suffixe: String) {
    guard let source = CGImageSourceCreateWithData(photo as CFData, nil), let type = CGImageSourceGetType(source) as String? else {
        throw CocoaError(.fileReadCorruptFile)
    }
    let (cote, finesse): (Int, Double)
    switch qualite {
    case .haute: return (photo, type == "public.jpeg" ? "jpg" : "heic")
    case .moyenne: (cote, finesse) = (2560, 0.8)
    case .legere: (cote, finesse) = (1920, 0.6)
    }
    let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: cote,
    ]
    guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw CocoaError(.fileReadCorruptFile) }
    for (format, suffixe) in [("public.heic", "heic"), ("public.jpeg", "jpg")] {
        let donnees = NSMutableData()
        guard let sortie = CGImageDestinationCreateWithData(donnees, format as CFString, 1, nil) else { continue }
        CGImageDestinationAddImage(sortie, image, [kCGImageDestinationLossyCompressionQuality: finesse] as CFDictionary)
        if CGImageDestinationFinalize(sortie) { return (donnees as Data, suffixe) }
    }
    throw CocoaError(.fileWriteUnknown)
}
