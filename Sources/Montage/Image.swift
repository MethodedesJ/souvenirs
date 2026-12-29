import CoreImage
import UIKit

/// Met une image à la taille de la vidéo, sur fond noir. Les réglages ne touchent que l'image, jamais les bandes.
func placer(_ image: CIImage, dans taille: CGSize, _ cadrage: Cadrage, _ ajustements: [Ajustement: Int] = [:]) -> CIImage {
    let cadre = CGRect(origin: .zero, size: taille)
    let (x, y) = (taille.width / image.extent.width, taille.height / image.extent.height)
    var echelle = cadrage == .recadre ? max(x, y) : min(x, y)
    // Un pixel de plus de chaque côté : sans lui, l'agrandissement assombrit les bords.
    if cadrage == .recadre, echelle != 1 { echelle *= 1 + 2 / min(taille.width, taille.height) }
    let placee = image.transformed(
        by: CGAffineTransform(translationX: -image.extent.midX, y: -image.extent.midY)
            .concatenating(CGAffineTransform(scaleX: echelle, y: echelle))
            .concatenating(CGAffineTransform(translationX: cadre.midX, y: cadre.midY)),
        highQualityDownsample: true)
    return ajuster(placee.cropped(to: cadre), ajustements).composited(over: CIImage(color: .black)).cropped(to: cadre)
}

/// Redresse une image de clip. `redresse` compte les lignes depuis le haut, Core Image depuis le bas.
func redresser(_ image: CIImage, _ redresse: CGAffineTransform) -> CIImage {
    let retourne = CGAffineTransform(scaleX: 1, y: -1)
    return image.transformed(by: retourne.concatenating(redresse).concatenating(retourne))
}

/// La date, à poser en bas à gauche de la vidéo.
func imageDate(_ texte: String, petitCote: CGFloat) -> CIImage {
    let police = UIFont.systemFont(ofSize: petitCote * 0.045, weight: .semibold)
    let ombre = NSShadow()
    ombre.shadowColor = UIColor.black.withAlphaComponent(0.6)
    ombre.shadowBlurRadius = police.pointSize * 0.25
    ombre.shadowOffset = .zero
    let ligne = NSAttributedString(string: texte, attributes: [.font: police, .foregroundColor: UIColor.white, .shadow: ombre])
    let marge = petitCote * 0.05
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let cadre = CGSize(width: (ligne.size().width + 2 * marge).rounded(.up), height: (ligne.size().height + 2 * marge).rounded(.up))
    let image = UIGraphicsImageRenderer(size: cadre, format: format).image { _ in ligne.draw(at: CGPoint(x: marge, y: marge)) }
    return CIImage(cgImage: image.cgImage!)
}
