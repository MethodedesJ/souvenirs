import CoreImage
import CoreImage.CIFilterBuiltins

/// Les réglages de « Ajuster » dans Photos. Neutres à zéro. Apple ne publie pas ses calculs : l'effet est proche, pas identique.
enum Ajustement: String, CaseIterable {
    case exposition, brillance, hautesLumieres, ombres, contraste, luminosite, pointNoir
    case saturation, vibrance, chaleur, teinte, nettete, definition, bruit, vignette

    var bornes: ClosedRange<Int> { [.nettete, .definition, .bruit].contains(self) ? 0...100 : -100...100 }

    var titre: String { textes.0 }
    var explication: String { textes.1 }

    private var textes: (String, String) {
        switch self {
        case .exposition: ("Exposition", "Éclaircit ou assombrit toute l'image, comme si plus ou moins de lumière était entrée.")
        case .brillance: ("Brillance", "Éclaire les zones sombres et retient les zones claires, pour faire ressortir les détails.")
        case .hautesLumieres: ("Hautes lumières", "Agit sur les zones claires. Vers la gauche, un ciel trop blanc retrouve ses détails.")
        case .ombres: ("Ombres", "Agit sur les zones sombres. Vers la droite, ce qui est dans l'ombre se voit mieux.")
        case .contraste: ("Contraste", "Écarte ou rapproche les zones claires et les zones sombres.")
        case .luminosite: ("Luminosité", "Éclaircit ou assombrit surtout les tons moyens.")
        case .pointNoir: ("Point noir", "Vers la droite, les zones sombres deviennent vraiment noires. Vers la gauche, elles deviennent grises.")
        case .saturation: ("Saturation", "Intensité des couleurs. Tout à gauche, la vidéo est en noir et blanc.")
        case .vibrance: ("Vibrance", "Renforce surtout les couleurs ternes, sans trop toucher aux couleurs déjà vives ni à la peau.")
        case .chaleur: ("Chaleur", "Vers la droite, l'image tire vers l'orange. Vers la gauche, vers le bleu.")
        case .teinte: ("Teinte", "Vers la droite, l'image tire vers le rose. Vers la gauche, vers le vert.")
        case .nettete: ("Netteté", "Rend les contours plus nets. Trop haut, l'image devient granuleuse.")
        case .definition: ("Définition", "Donne du relief en renforçant le contraste entre zones voisines.")
        case .bruit: ("Réduction du bruit", "Lisse le grain des images prises dans le noir. Trop haut, les détails s'effacent.")
        case .vignette: ("Vignette", "Vers la droite, les coins s'assombrissent. Vers la gauche, ils s'éclaircissent.")
        }
    }
}

/// Applique les réglages à une image, sans changer son cadre.
func ajuster(_ image: CIImage, _ valeurs: [Ajustement: Int]) -> CIImage {
    guard !valeurs.isEmpty else { return image }
    func v(_ a: Ajustement) -> Float { Float(valeurs[a] ?? 0) / 100 }
    let cadre = image.extent
    // Prolongée sans fin : les filtres qui regardent les voisins n'assombrissent pas les bords.
    var sortie = image.clampedToExtent()
    func passer(_ filtre: CIFilter & CIFilterProtocol) {
        filtre.setValue(sortie, forKey: kCIInputImageKey)
        sortie = filtre.outputImage ?? sortie
    }

    if v(.bruit) != 0 {
        let f = CIFilter.noiseReduction()
        (f.noiseLevel, f.sharpness) = (0.1 * v(.bruit), 0)
        passer(f)
    }
    if v(.exposition) != 0 {
        let f = CIFilter.exposureAdjust()
        f.ev = 1.5 * v(.exposition)
        passer(f)
    }
    let tons: [Ajustement] = [.brillance, .hautesLumieres, .ombres, .contraste, .luminosite, .pointNoir]
    if tons.contains(where: { v($0) != 0 }) {
        let f = CIFilter.colorCurves()
        let courbe: [Float] = courbeDesTons(valeurs).flatMap { [$0.y, $0.y, $0.y] }
        f.curvesData = courbe.withUnsafeBytes { Data($0) }
        f.curvesDomain = CIVector(x: 0, y: 1)
        f.colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        passer(f)
    }
    if v(.chaleur) != 0 || v(.teinte) != 0 {
        let f = CIFilter.colorMatrix()
        let (chaleur, teinte) = (0.35 * v(.chaleur), 0.12 * v(.teinte))
        f.rVector = CIVector(x: CGFloat(exp2(teinte + chaleur)), y: 0, z: 0, w: 0)
        f.gVector = CIVector(x: 0, y: CGFloat(exp2(-2 * teinte)), z: 0, w: 0)
        f.bVector = CIVector(x: 0, y: 0, z: CGFloat(exp2(teinte - chaleur)), w: 0)
        passer(f)
    }
    if v(.saturation) != 0 {
        let f = CIFilter.colorControls()
        f.saturation = 1 + v(.saturation)
        passer(f)
    }
    if v(.vibrance) != 0 {
        let f = CIFilter.vibrance()
        f.amount = v(.vibrance)
        passer(f)
    }
    if v(.definition) != 0 {
        let f = CIFilter.unsharpMask()
        (f.radius, f.intensity) = (Float(min(cadre.width, cadre.height)) * 0.02, 0.8 * v(.definition))
        passer(f)
    }
    if v(.nettete) != 0 {
        let f = CIFilter.sharpenLuminance()
        (f.radius, f.sharpness) = (1.7, 1.5 * v(.nettete))
        passer(f)
    }
    if v(.vignette) != 0 {
        let coins = CIFilter.exposureAdjust()
        coins.inputImage = sortie
        coins.ev = -1.2 * v(.vignette)
        let rayon = Float(hypot(cadre.width, cadre.height) / 2)
        let masque = CIFilter.radialGradient()
        masque.center = CGPoint(x: cadre.midX, y: cadre.midY)
        (masque.radius0, masque.radius1) = (rayon * 0.35, rayon)
        (masque.color0, masque.color1) = (.black, .white)
        let f = CIFilter.blendWithMask()
        f.inputImage = coins.outputImage
        f.backgroundImage = sortie
        f.maskImage = masque.outputImage
        sortie = f.outputImage ?? sortie
    }
    return sortie.cropped(to: cadre)
}

/// La courbe qui réunit les réglages de lumière. Elle monte toujours : aucun ton ne passe devant un autre.
func courbeDesTons(_ valeurs: [Ajustement: Int]) -> [SIMD2<Float>] {
    func v(_ a: Ajustement) -> Double { Double(valeurs[a] ?? 0) / 100 }
    /// Une bosse du côté sombre. Moins forte vers le bas : au-delà, la courbe redescendrait.
    func ombres(_ x: Double, _ force: Double) -> Double { x + force * (force > 0 ? 1.2 : 0.8) * x * pow(1 - x, 3) }
    func clairs(_ x: Double, _ force: Double) -> Double { 1 - ombres(1 - x, -force) }

    return (0...64).map { rang in
        let depart = Double(rang) / 64
        var y = ombres(depart, v(.ombres))
        y = clairs(y, v(.hautesLumieres))
        y = clairs(ombres(y, 0.6 * v(.brillance)), -0.4 * v(.brillance))
        y += 0.9 * v(.contraste) * (y * y * (3 - 2 * y) - y)
        y = pow(y, exp2(-0.5 * v(.luminosite)))
        let noir = v(.pointNoir)
        y = noir > 0 ? y * y * (1 + 0.3 * noir) / (y + 0.3 * noir) : y - 0.1 * noir * (1 - y)
        return SIMD2(Float(depart), Float(y))
    }
}
