import Foundation

protocol Choix: CaseIterable, Hashable { var nom: String { get } }

enum SouvenirsGardes: String, Choix {
    case tous, unParJour
    var nom: String { self == .tous ? "Tous" : "Un par jour" }
}

enum FormatVideo: String, Choix {
    case vertical, horizontal, carre
    var nom: String {
        switch self {
        case .vertical: "Vertical"
        case .horizontal: "Horizontal"
        case .carre: "Carré"
        }
    }
}

enum Cadrage: String, Choix {
    case recadre, bandes
    var nom: String { self == .recadre ? "Recadré" : "Avec bandes" }
}

enum QualiteVideo: Int, Choix {
    case p720 = 720, p1080 = 1080, p2160 = 2160
    var nom: String { self == .p2160 ? "4K" : "\(rawValue)p" }
}

enum QualitePhoto: String, Choix {
    case haute, moyenne, legere
    var nom: String {
        switch self {
        case .haute: "Haute"
        case .moyenne: "Moyenne"
        case .legere: "Légère"
        }
    }
}

enum Compression: String, Choix {
    case faible, moyenne, forte
    var nom: String { rawValue.capitalized }
}

enum Apparence: String, Choix {
    case automatique, claire, sombre
    var nom: String { rawValue.capitalized }
}

/// Les durées et la vitesse sont en dixièmes : 10 vaut 1 s, ou ×1.
struct Options: Equatable {
    static let bornesDuree = 3...30, bornesDureeMax = 10...30, bornesVitesse = 10...30, bornesFinDeJournee = 0...5

    var souvenirsGardes = SouvenirsGardes.tous
    var dureePhoto = 10
    private(set) var dureeVideo = 10
    /// Tout en haut, rien n'est condensé.
    var dureeCondensee = 30
    var vitesseVideo = 10
    var format = FormatVideo.vertical
    var cadrage = Cadrage.recadre
    var sonGarde = true
    var dateAffichee = false
    var qualiteFinale = QualiteVideo.p1080
    private(set) var dureeMaxFilmee = 10
    var qualitePhoto = QualitePhoto.haute
    var qualiteVideo = QualiteVideo.p1080
    var imagesParSeconde = 30
    var compression = Compression.moyenne
    var finDeJournee = 0
    var apparence = Apparence.automatique
    var copieDansPhotos = true
    /// Sans valeur nulle : deux options égales s'écrivent pareil.
    var ajustements: [Ajustement: Int] = [:]

    /// Refuse, sans rien changer, une durée plus longue que ce qui est filmé.
    mutating func fixerDureeVideo(_ dixiemes: Int) -> Bool {
        guard dixiemes <= dureeMaxFilmee else { return false }
        dureeVideo = dixiemes
        return true
    }

    mutating func fixerDureeMaxFilmee(_ dixiemes: Int) {
        dureeMaxFilmee = dixiemes
        dureeVideo = min(dureeVideo, dixiemes)
    }

    var tailleFinale: CGSize {
        let petit = qualiteFinale.rawValue, grand = petit * 16 / 9
        switch format {
        case .vertical: return CGSize(width: petit, height: grand)
        case .horizontal: return CGSize(width: grand, height: petit)
        case .carre: return CGSize(width: petit, height: petit)
        }
    }
}

/// Une clé par option : une option ajoutée plus tard ne touche pas aux autres.
struct MagasinOptions {
    private let reglages: UserDefaults
    init(_ reglages: UserDefaults) { self.reglages = reglages }

    func lire() -> Options {
        var o = Options()
        o.souvenirsGardes = choix("souvenirsGardes", o.souvenirsGardes)
        o.dureePhoto = entier("dureePhoto", o.dureePhoto, Options.bornesDuree)
        o.fixerDureeMaxFilmee(entier("dureeMaxFilmee", o.dureeMaxFilmee, Options.bornesDureeMax))
        _ = o.fixerDureeVideo(min(entier("dureeVideo", o.dureeVideo, Options.bornesDuree), o.dureeMaxFilmee))
        o.dureeCondensee = entier("dureeCondensee", o.dureeCondensee, Options.bornesDuree)
        o.vitesseVideo = entier("vitesseVideo", o.vitesseVideo, Options.bornesVitesse)
        o.format = choix("format", o.format)
        o.cadrage = choix("cadrage", o.cadrage)
        o.sonGarde = reglages.object(forKey: "sonGarde") as? Bool ?? o.sonGarde
        o.dateAffichee = reglages.object(forKey: "dateAffichee") as? Bool ?? o.dateAffichee
        o.qualiteFinale = QualiteVideo(rawValue: reglages.integer(forKey: "qualiteFinale")) ?? o.qualiteFinale
        o.qualitePhoto = choix("qualitePhoto", o.qualitePhoto)
        o.qualiteVideo = QualiteVideo(rawValue: reglages.integer(forKey: "qualiteVideo")) ?? o.qualiteVideo
        o.imagesParSeconde = reglages.integer(forKey: "imagesParSeconde") == 60 ? 60 : 30
        o.compression = choix("compression", o.compression)
        o.finDeJournee = entier("finDeJournee", o.finDeJournee, Options.bornesFinDeJournee)
        o.apparence = choix("apparence", o.apparence)
        o.copieDansPhotos = reglages.object(forKey: "copieDansPhotos") as? Bool ?? o.copieDansPhotos
        for a in Ajustement.allCases {
            let valeur = entier(cle(a), 0, a.bornes)
            if valeur != 0 { o.ajustements[a] = valeur }
        }
        return o
    }

    func ecrire(_ o: Options) {
        let valeurs: [String: Any] = [
            "souvenirsGardes": o.souvenirsGardes.rawValue, "dureePhoto": o.dureePhoto, "dureeVideo": o.dureeVideo,
            "dureeCondensee": o.dureeCondensee, "vitesseVideo": o.vitesseVideo, "format": o.format.rawValue, "cadrage": o.cadrage.rawValue,
            "sonGarde": o.sonGarde, "dateAffichee": o.dateAffichee, "qualiteFinale": o.qualiteFinale.rawValue,
            "dureeMaxFilmee": o.dureeMaxFilmee, "qualitePhoto": o.qualitePhoto.rawValue, "qualiteVideo": o.qualiteVideo.rawValue,
            "imagesParSeconde": o.imagesParSeconde, "compression": o.compression.rawValue, "finDeJournee": o.finDeJournee,
            "apparence": o.apparence.rawValue, "copieDansPhotos": o.copieDansPhotos,
        ]
        for (cle, valeur) in valeurs { reglages.set(valeur, forKey: cle) }
        for a in Ajustement.allCases { reglages.set(o.ajustements[a], forKey: cle(a)) }
    }

    private func cle(_ a: Ajustement) -> String { "ajuster-\(a.rawValue)" }

    /// Souvenirs dont la copie vers Photos n'est pas encore faite.
    var copiesEnAttente: Set<String> {
        get { Set(reglages.stringArray(forKey: "copiesEnAttente") ?? []) }
        nonmutating set { reglages.set(Array(newValue), forKey: "copiesEnAttente") }
    }

    /// Vrai la première fois seulement. Sert aux messages à ne dire qu'une fois.
    func premiereFois(_ cle: String) -> Bool {
        defer { reglages.set(true, forKey: "dit-\(cle)") }
        return !reglages.bool(forKey: "dit-\(cle)")
    }

    private func choix<T: RawRepresentable<String>>(_ cle: String, _ defaut: T) -> T {
        reglages.string(forKey: cle).flatMap(T.init(rawValue:)) ?? defaut
    }

    private func entier(_ cle: String, _ defaut: Int, _ bornes: ClosedRange<Int>) -> Int {
        guard reglages.object(forKey: cle) != nil else { return defaut }
        return min(max(reglages.integer(forKey: cle), bornes.lowerBound), bornes.upperBound)
    }
}

enum Groupe: String, CaseIterable { case video = "La vidéo", capture = "La capture", app = "L'app" }

/// Les lignes de l'écran des options, dans l'ordre où elles s'affichent.
enum Reglage: CaseIterable {
    case souvenirsGardes, dureePhoto, dureeVideo, dureeCondensee, vitesseVideo, format, cadrage, sonGarde, dateAffichee, qualiteFinale, ajuster
    case dureeMaxFilmee, qualitePhoto, qualiteVideo, imagesParSeconde, compression, finDeJournee
    case apparence, copieDansPhotos

    var groupe: Groupe {
        switch self {
        case .souvenirsGardes, .dureePhoto, .dureeVideo, .dureeCondensee, .vitesseVideo, .format, .cadrage, .sonGarde, .dateAffichee, .ajuster, .qualiteFinale: .video
        case .dureeMaxFilmee, .qualitePhoto, .qualiteVideo, .imagesParSeconde, .compression, .finDeJournee: .capture
        case .apparence, .copieDansPhotos: .app
        }
    }

    var titre: String { textes.0 }
    var explication: String { textes.1 }

    private var textes: (String, String) {
        switch self {
        case .souvenirsGardes: ("Souvenirs gardés", "Tous : chaque souvenir coché passe dans la vidéo. Un par jour : en cocher un autre remplace le premier.")
        case .dureePhoto: ("Durée d'une photo", "Temps pendant lequel chaque photo reste à l'écran dans la vidéo finale.")
        case .dureeVideo: ("Couper les vidéos", "Un clip plus long que cette durée est coupé, sans être accéléré. Elle ne peut pas dépasser la durée filmée.")
        case .dureeCondensee: ("Condenser les vidéos", "Le clip entier est montré, accéléré juste assez pour tenir dans cette durée. À 0,7 s, un clip filmé en 1 s passe en entier en 0,7 s. Un clip déjà plus court ne change pas.")
        case .vitesseVideo: ("Accélérer les vidéos", "Vitesse des clips dans la vidéo finale. À ×2, un clip filmé en 2 s passe en 1 s, et un clip filmé en 1 s passe en 0,5 s.")
        case .format: ("Format vidéo", "Forme de la vidéo finale.")
        case .cadrage: ("Cadrage", "Recadré : l'image remplit l'écran, ses bords peuvent être coupés. Avec bandes : l'image est entière, entourée de noir.")
        case .sonGarde: ("Son des vidéos", "Garde ou retire le son enregistré avec chaque clip.")
        case .dateAffichee: ("Date affichée", "Affiche le jour dans un coin de la vidéo.")
        case .ajuster: ("Ajuster l'image", "Change les couleurs et la lumière de toute la vidéo finale. Tes souvenirs gardés ne changent pas.")
        case .qualiteFinale: ("Qualité de la vidéo finale", "Finesse de la vidéo créée. Au-delà de la qualité filmée, elle pèse plus lourd sans être plus nette.")
        case .dureeMaxFilmee: ("Durée max filmée", "Durée maximale d'un appui long. Un clip déjà filmé ne pourra pas être rallongé ensuite.")
        case .qualitePhoto: ("Qualité photo", "Plus la qualité est haute, plus chaque photo prend de place sur ton iPhone.")
        case .qualiteVideo: ("Qualité vidéo", "Finesse des clips filmés. La 4K est plus nette mais beaucoup plus lourde.")
        case .imagesParSeconde: ("Images par seconde", "60 rend les mouvements plus fluides et les clips plus lourds.")
        case .compression: ("Compression vidéo", "Forte : les clips prennent moins de place, avec moins de détails.")
        case .finDeJournee: ("Fin de la journée", "Un souvenir pris avant cette heure compte pour la veille. Utile pour les soirées.")
        case .apparence: ("Apparence", "Automatique : l'app suit le mode clair ou sombre de ton iPhone.")
        case .copieDansPhotos: ("Copie dans Photos", "Garde aussi chaque souvenir dans un album de Photos, au cas où l'app serait supprimée.")
        }
    }
}

/// Bits par seconde, à 0,25, 0,15 ou 0,08 bit par pixel.
func debit(largeur: Int, hauteur: Int, ips: Int, compression: Compression) -> Int {
    let centiemes = switch compression {
    case .faible: 25
    case .moyenne: 15
    case .forte: 8
    }
    return largeur * hauteur * ips * centiemes / 100
}

func secondes(_ dixiemes: Int) -> String { "\(dixiemes / 10),\(dixiemes % 10) s" }

func vitesse(_ dixiemes: Int) -> String {
    dixiemes % 10 == 0 ? "×\(dixiemes / 10)" : "×\(dixiemes / 10),\(dixiemes % 10)"
}
