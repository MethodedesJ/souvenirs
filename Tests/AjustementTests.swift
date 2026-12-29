import CoreImage
import XCTest
@testable import Souvenirs

final class AjustementTests: XCTestCase {
    private let contexte = CIContext()
    private let carre = CGRect(x: 0, y: 0, width: 200, height: 200)

    private func uni(_ r: Int, _ v: Int, _ b: Int) -> CIImage {
        CIImage(color: CIColor(red: CGFloat(r) / 255, green: CGFloat(v) / 255, blue: CGFloat(b) / 255)).cropped(to: carre)
    }

    /// Rouge, vert et bleu d'un point, de 0 à 255.
    private func rvb(_ image: CIImage, _ x: Int = 100, _ y: Int = 100) -> [Int] {
        var octets = [UInt8](repeating: 0, count: 4)
        contexte.render(image, toBitmap: &octets, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
                        format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
        return octets.prefix(3).map(Int.init)
    }

    /// Ce que devient un gris.
    private func gris(_ depart: Int, _ reglage: Ajustement, _ valeur: Int) -> Int {
        rvb(ajuster(uni(depart, depart, depart), [reglage: valeur]))[1]
    }

    func test_sans_reglage_rien_ne_change() {
        let image = uni(180, 100, 60)
        XCTAssertTrue(ajuster(image, [:]) === image)
    }

    func test_lumiere() {
        XCTAssertGreaterThan(gris(100, .exposition, 50), 115)
        XCTAssertLessThan(gris(100, .exposition, -50), 85)
        XCTAssertGreaterThan(gris(120, .luminosite, 100), 135)
        XCTAssertLessThan(gris(120, .luminosite, -100), 105)
        XCTAssertGreaterThan(gris(60, .brillance, 100), 70)
        XCTAssertLessThan(gris(60, .contraste, 100), 50)
        XCTAssertGreaterThan(gris(200, .contraste, 100), 210)
        XCTAssertLessThan(gris(25, .pointNoir, 100), 10)
        XCTAssertGreaterThan(gris(0, .pointNoir, -100), 15)
    }

    /// Les ombres ne touchent presque pas aux clairs, et l'inverse.
    func test_ombres_et_hautes_lumieres_separees() {
        XCTAssertGreaterThan(gris(60, .ombres, 100), 80)
        XCTAssertEqual(gris(215, .ombres, 100), 215, accuracy: 10)
        XCTAssertLessThan(gris(200, .hautesLumieres, -100), 180)
        XCTAssertEqual(gris(40, .hautesLumieres, -100), 40, accuracy: 10)
    }

    func test_couleurs() {
        func ecart(_ c: [Int]) -> Int { c.max()! - c.min()! }
        let terne = uni(150, 125, 110)
        XCTAssertLessThan(ecart(rvb(ajuster(terne, [.saturation: -100]))), 4)
        XCTAssertGreaterThan(ecart(rvb(ajuster(terne, [.saturation: 100]))), 60)
        XCTAssertGreaterThan(ecart(rvb(ajuster(terne, [.vibrance: 100]))), 45)

        let neutre = uni(128, 128, 128)
        let chaud = rvb(ajuster(neutre, [.chaleur: 100])), froid = rvb(ajuster(neutre, [.chaleur: -100]))
        XCTAssertGreaterThan(chaud[0], chaud[2] + 20, "\(chaud)")
        XCTAssertGreaterThan(froid[2], froid[0] + 20, "\(froid)")
        let magenta = rvb(ajuster(neutre, [.teinte: 100])), vert = rvb(ajuster(neutre, [.teinte: -100]))
        XCTAssertGreaterThan((magenta[0] + magenta[2]) / 2, magenta[1] + 8, "\(magenta)")
        XCTAssertGreaterThan(vert[1], (vert[0] + vert[2]) / 2 + 8, "\(vert)")
    }

    /// Un bord plus net s'assombrit du côté sombre et s'éclaire du côté clair, sans finir cerné de noir.
    func test_nettete_et_definition() {
        let bord = uni(160, 160, 160).cropped(to: CGRect(x: 100, y: 0, width: 100, height: 200)).composited(over: uni(90, 90, 90))
        for reglage in [Ajustement.nettete, .definition] {
            let image = ajuster(bord, [reglage: 100])
            XCTAssertLessThan(rvb(image, 99)[1], 87, reglage.titre)
            XCTAssertGreaterThan(rvb(image, 99)[1], 40, reglage.titre)
            XCTAssertGreaterThan(rvb(image, 100)[1], 163, reglage.titre)
        }
    }

    func test_bruit_reduit() {
        let grain = CIFilter(name: "CICheckerboardGenerator", parameters: [
            "inputColor0": CIColor(red: 0.47, green: 0.47, blue: 0.47), "inputColor1": CIColor(red: 0.50, green: 0.50, blue: 0.50), "inputWidth": 1,
        ])!.outputImage!.cropped(to: carre)
        func ecart(_ image: CIImage) -> Int {
            let points = (0..<8).map { rvb(image, 96 + $0)[1] }
            return points.max()! - points.min()!
        }
        XCTAssertLessThan(ecart(ajuster(grain, [.bruit: 100])), ecart(grain))
    }

    func test_vignette() {
        let image = uni(160, 160, 160)
        XCTAssertLessThan(rvb(ajuster(image, [.vignette: 100]), 3, 3)[1], 135)
        XCTAssertGreaterThan(rvb(ajuster(image, [.vignette: -100]), 3, 3)[1], 170)
        XCTAssertEqual(rvb(ajuster(image, [.vignette: 100]))[1], 160, accuracy: 6)
    }

    /// Tous les réglages poussés à fond, dans tous les sens : la courbe monte toujours, donc aucune couleur ne s'inverse.
    func test_la_courbe_monte_toujours() {
        let reglages: [Ajustement] = [.brillance, .hautesLumieres, .ombres, .contraste, .luminosite, .pointNoir]
        for numero in 0..<729 {
            var reste = numero, valeurs: [Ajustement: Int] = [:]
            for reglage in reglages {
                valeurs[reglage] = (reste % 3 - 1) * 100
                reste /= 3
            }
            let points = courbeDesTons(valeurs)
            for (a, b) in zip(points, points.dropFirst()) {
                XCTAssertLessThan(a.x, b.x, "\(valeurs)")
                XCTAssertLessThan(a.y, b.y, "\(valeurs)")
            }
            XCTAssertTrue(points.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) }, "\(valeurs)")
        }
    }

    func test_le_cadre_ne_bouge_pas() {
        let tout = Dictionary(uniqueKeysWithValues: Ajustement.allCases.map { ($0, $0.bornes.upperBound) })
        XCTAssertEqual(ajuster(uni(120, 90, 60), tout).extent, carre)
    }

    func test_les_bandes_restent_noires() {
        let large = uni(120, 120, 120).cropped(to: CGRect(x: 0, y: 0, width: 200, height: 100))
        let image = placer(large, dans: CGSize(width: 200, height: 400), .bandes, [.pointNoir: -100, .luminosite: 100])
        XCTAssertEqual(rvb(image, 100, 390), [0, 0, 0])
        XCTAssertGreaterThan(rvb(image, 100, 200)[1], 130)
    }

    func test_explications() {
        XCTAssertEqual(Ajustement.allCases.count, 15)
        XCTAssertEqual(Set(Ajustement.allCases.map(\.titre)).count, 15)
        for reglage in Ajustement.allCases {
            XCTAssertFalse(reglage.explication.isEmpty, reglage.titre)
            XCTAssertNil((reglage.titre + reglage.explication).rangeOfCharacter(from: CharacterSet(charactersIn: "\u{2014}\u{00B7}")), reglage.titre)
        }
    }
}
