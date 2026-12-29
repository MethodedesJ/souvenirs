import AVFoundation
import XCTest
@testable import Souvenirs

final class MontageTests: XCTestCase {
    private var dossier: URL!
    private var options = Options()
    private var numero = 0

    override func setUpWithError() throws {
        dossier = dossierNeuf()
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        options.qualiteFinale = .p720
    }

    // MARK: Fabriques

    private func souvenir(_ genre: Souvenir.Genre, _ suffixe: String) -> Souvenir {
        numero += 1
        return Souvenir(id: "\(numero)", jour: Jour("2026-12-28")!, genre: genre, fichier: dossier.appending(path: "\(numero).\(suffixe)"))
    }

    private func photo(_ haut: UIColor, _ bas: UIColor? = nil, taille: CGSize = CGSize(width: 360, height: 640)) throws -> Souvenir {
        let s = souvenir(.photo, "jpg")
        try Demo.photo(taille: taille, vers: s.fichier, Demo.couleurs(haut, bas ?? haut))
        return s
    }

    private func clip(_ dureeMs: Int, son: Bool = false, tourne: Bool = false, _ dessin: Demo.Dessin) async throws -> Souvenir {
        let s = souvenir(.video(dureeMs: dureeMs), "mov")
        try await Demo.clip(taille: CGSize(width: 360, height: 640), dureeMs: dureeMs, son: son, tourne: tourne, vers: s.fichier, dessin)
        return s
    }

    private let vertPuisRouge: Demo.Dessin = { ctx, taille, avancement in
        ctx.setFillColor((avancement < 0.5 ? UIColor.green : .red).cgColor)
        ctx.fill(CGRect(origin: .zero, size: taille))
    }

    private var sortie: URL { dossier.appending(path: "mois.mp4") }

    @discardableResult
    private func monter(_ souvenirs: [Souvenir], progression: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> [Souvenir] {
        try await Montage(souvenirs: souvenirs, options: options)
            .creer(vers: sortie, temporaire: dossier.appending(path: "en-cours.mp4"), progression: progression)
    }

    // MARK: Mesures

    private struct Image {
        let largeur: Int, hauteur: Int, octets: [UInt8]
        /// Position de 0 à 1, depuis le coin haut gauche.
        func rvb(_ x: Double, _ y: Double) -> [Int] {
            let i = (Int(y * Double(hauteur - 1)) * largeur + Int(x * Double(largeur - 1))) * 4
            return octets[i..<i + 3].map(Int.init)
        }
        func couleur(_ x: Double = 0.5, _ y: Double = 0.5) -> String {
            let c = rvb(x, y)
            if c.max()! < 40 { return "noir" }
            return ["rouge", "vert", "bleu"][c.firstIndex(of: c.max()!)!]
        }
    }

    private func image(a seconde: Double) async throws -> Image {
        let generateur = AVAssetImageGenerator(asset: AVURLAsset(url: sortie))
        generateur.requestedTimeToleranceBefore = .zero
        generateur.requestedTimeToleranceAfter = .zero
        let cg = try await generateur.image(at: CMTime(seconds: seconde, preferredTimescale: 600)).image
        var octets = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = CGContext(data: &octets, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        return Image(largeur: cg.width, hauteur: cg.height, octets: octets)
    }

    private func duree() async throws -> Double { try await AVURLAsset(url: sortie).load(.duration).seconds }

    /// Volume moyen entre deux instants, et durée de la piste son. `nil` s'il n'y a pas de piste.
    private func son(_ debut: Double, _ fin: Double) async throws -> (volume: Double, duree: Double)? {
        let actif = AVURLAsset(url: sortie)
        guard let piste = try await actif.loadTracks(withMediaType: .audio).first else { return nil }
        let lecteur = try AVAssetReader(asset: actif)
        let lu = AVAssetReaderTrackOutput(track: piste, outputSettings: Son.pcm)
        lecteur.add(lu)
        lecteur.startReading()
        var valeurs: [Int16] = []
        while let tampon = lu.copyNextSampleBuffer() {
            guard let bloc = CMSampleBufferGetDataBuffer(tampon) else { continue }
            var morceau = [Int16](repeating: 0, count: CMBlockBufferGetDataLength(bloc) / 2)
            CMBlockBufferCopyDataBytes(bloc, atOffset: 0, dataLength: morceau.count * 2, destination: &morceau)
            valeurs += morceau
        }
        let voulu = valeurs[Int(debut * 88200)..<min(Int(fin * 88200), valeurs.count)]
        let energie = voulu.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(voulu.count)
        return (energie.squareRoot(), try await piste.load(.timeRange).duration.seconds)
    }

    // MARK: Tests

    func test_duree_et_taille() async throws {
        options.dureePhoto = 7
        let ignores = try await monter([try photo(.red), try await clip(1000, Demo.couleurs(.blue, .blue))])
        XCTAssertEqual(ignores, [])
        let mesuree = try await duree()
        XCTAssertEqual(mesuree, 1.7, accuracy: 0.04)
        let vue = try await image(a: 0.1)
        XCTAssertEqual([vue.largeur, vue.hauteur], [720, 1280])
    }

    func test_ordre() async throws {
        options.dureePhoto = 7
        try await monter([try photo(.red), try await clip(1000, Demo.couleurs(.blue, .blue))])
        let debut = try await image(a: 0.35).couleur(), suite = try await image(a: 1.2).couleur()
        XCTAssertEqual([debut, suite], ["rouge", "bleu"])
    }

    func test_cadrage() async throws {
        options.dureePhoto = 3
        let large = try photo(.green, taille: CGSize(width: 640, height: 360))
        options.cadrage = .bandes
        try await monter([large])
        let bandes = try await image(a: 0.1)
        XCTAssertEqual([bandes.couleur(0.5, 0.02), bandes.couleur(), bandes.couleur(0.5, 0.98)], ["noir", "vert", "noir"])
        options.cadrage = .recadre
        try await monter([large])
        let recadre = try await image(a: 0.1)
        XCTAssertEqual([recadre.couleur(0, 0), recadre.couleur(), recadre.couleur(1, 1)], ["vert", "vert", "vert"])
    }

    func test_clip_tourne_est_droit() async throws {
        try await monter([try await clip(500, tourne: true, Demo.couleurs(.green, .red))])
        let vue = try await image(a: 0.2)
        XCTAssertEqual([vue.couleur(0.5, 0.1), vue.couleur(0.5, 0.9)], ["vert", "rouge"])
    }

    func test_son() async throws {
        options.dureePhoto = 7
        let souvenirs = [try photo(.red), try await clip(1000, son: true, Demo.couleurs(.blue, .blue))]
        try await monter(souvenirs)
        let mesures = try await (son(0, 0.6), son(0.9, 1.5))
        let photo = try XCTUnwrap(mesures.0), clip = try XCTUnwrap(mesures.1)
        XCTAssertEqual(photo.duree, 1.7, accuracy: 0.05)
        XCTAssertLessThan(photo.volume, 50)
        XCTAssertGreaterThan(clip.volume, 1000)

        options.sonGarde = false
        try await monter(souvenirs)
        let coupe = try await son(0, 1)
        XCTAssertNil(coupe)
    }

    func test_acceleration() async throws {
        options.vitesseVideo = 20
        let clip = try await clip(2000, son: true, vertPuisRouge)
        try await monter([clip, try photo(.blue)])
        let mesuree = try await duree()
        XCTAssertEqual(mesuree, 2, accuracy: 0.04)
        var couleurs: [String] = []
        for seconde in [0.25, 0.75, 1.1, 1.9] { couleurs.append(try await image(a: seconde).couleur()) }
        XCTAssertEqual(couleurs, ["vert", "rouge", "bleu", "bleu"])
        let mesures = try await (son(0.1, 0.9), son(1.2, 1.9))
        XCTAssertEqual(try XCTUnwrap(mesures.0).duree, 2, accuracy: 0.05)
        XCTAssertGreaterThan(try XCTUnwrap(mesures.0).volume, 1000)
        XCTAssertLessThan(try XCTUnwrap(mesures.1).volume, 50)
    }

    /// Deux secondes filmées tiennent en 0,7 s : la fin du clip est là, et son son aussi.
    func test_condenser() async throws {
        options.dureeCondensee = 7
        try await monter([try await clip(2000, son: true, vertPuisRouge), try photo(.blue)])
        let mesuree = try await duree()
        XCTAssertEqual(mesuree, 1.7, accuracy: 0.04)
        var couleurs: [String] = []
        for seconde in [0.05, 0.3, 0.4, 0.65, 0.8] { couleurs.append(try await image(a: seconde).couleur()) }
        XCTAssertEqual(couleurs, ["vert", "vert", "rouge", "rouge", "bleu"])
        let mesures = try await (son(0.4, 0.65), son(0.9, 1.6))
        XCTAssertGreaterThan(try XCTUnwrap(mesures.0).volume, 1000)
        XCTAssertLessThan(try XCTUnwrap(mesures.1).volume, 50)
    }

    /// Photos et clips, dans la vidéo seulement.
    func test_ajustements() async throws {
        options.dureePhoto = 5
        options.ajustements = [.saturation: -100]
        try await monter([try photo(.red), try await clip(1000, Demo.couleurs(.blue, .blue))])
        for seconde in [0.2, 1.0] {
            let couleur = try await image(a: seconde).rvb(0.5, 0.5)
            XCTAssertLessThan(couleur.max()! - couleur.min()!, 12, "\(couleur)")
        }
    }

    func test_date_affichee() async throws {
        options.dureePhoto = 3
        let souvenirs = [try photo(.blue)]
        func clairs() async throws -> Int {
            try await monter(souvenirs)
            let vue = try await image(a: 0.1)
            var nombre = 0
            for x in stride(from: 0.0, to: 0.5, by: 0.005) {
                for y in stride(from: 0.88, to: 1.0, by: 0.002) where vue.rvb(x, y).min()! > 180 { nombre += 1 }
            }
            return nombre
        }
        let sans = try await clairs()
        options.dateAffichee = true
        let avec = try await clairs()
        XCTAssertEqual(sans, 0)
        XCTAssertGreaterThan(avec, 20)
    }

    func test_souvenir_illisible_ignore() async throws {
        let abime = souvenir(.photo, "heic")
        try Data("pas une image".utf8).write(to: abime.fichier)
        let clipAbime = souvenir(.video(dureeMs: 1000), "mov")
        try Data("pas un clip".utf8).write(to: clipAbime.fichier)
        let absent = souvenir(.photo, "heic")
        let ignores = try await monter([try photo(.red), abime, clipAbime, absent, try photo(.blue)])
        XCTAssertEqual(ignores, [abime, clipAbime, absent])
        let mesuree = try await duree()
        XCTAssertEqual(mesuree, 2, accuracy: 0.04)
    }

    func test_aucun_souvenir() async throws {
        await attendre(.aucunSouvenir) { try await self.monter([]) }
    }

    func test_aucun_lisible() async throws {
        await attendre(.aucunLisible) { try await self.monter([self.souvenir(.photo, "heic")]) }
    }

    func test_annulation_garde_la_video_precedente() async throws {
        let avant = Data("vidéo précédente".utf8)
        try avant.write(to: sortie)
        options.dureePhoto = 30
        let souvenirs = try (0..<10).map { _ in try photo(.red) }
        let demarre = expectation(description: "création en cours")
        demarre.assertForOverFulfill = false
        let creation = Task { try await self.monter(souvenirs) { if $0 > 0.01 { demarre.fulfill() } } }
        await fulfillment(of: [demarre], timeout: 60)
        creation.cancel()
        await attendre(.interrompu) { _ = try await creation.value }
        XCTAssertEqual(try Data(contentsOf: sortie), avant)
    }

    func test_mois_charge() async throws {
        options.dureePhoto = 3
        let rouge = try photo(.red)
        try await monter(Array(repeating: rouge, count: 60))
        let mesuree = try await duree()
        XCTAssertEqual(mesuree, 18, accuracy: 0.04)
    }

    private func attendre(_ attendue: ErreurMontage, _ corps: () async throws -> Void) async {
        do {
            try await corps()
            XCTFail("aucune erreur")
        } catch {
            XCTAssertEqual(error as? ErreurMontage, attendue)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: dossier.appending(path: "en-cours.mp4").path))
        if attendue != .interrompu { XCTAssertFalse(FileManager.default.fileExists(atPath: sortie.path)) }
    }
}
