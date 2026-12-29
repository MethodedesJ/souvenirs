import Foundation

/// Les choix faits à la main, séparés pour chaque mode.
struct Coches: Codable, Equatable {
    private var decoches: Set<String> = []
    /// Par jour, l'identifiant choisi. La chaîne vide veut dire « aucun ».
    private var choisis: [String: String] = [:]

    init() {}

    func contient(_ s: Souvenir, parmi duJour: [Souvenir], mode: SouvenirsGardes) -> Bool {
        switch mode {
        case .tous: !decoches.contains(s.id)
        case .unParJour: s.id == (choisis[s.jour.texte] ?? (duJour.first(where: \.estVideo) ?? duJour.first)?.id)
        }
    }

    mutating func basculer(_ s: Souvenir, parmi duJour: [Souvenir], mode: SouvenirsGardes) {
        switch mode {
        case .tous: decoches.formSymmetricDifference([s.id])
        case .unParJour: choisis[s.jour.texte] = contient(s, parmi: duJour, mode: mode) ? "" : s.id
        }
    }

    mutating func oublier(_ s: Souvenir) {
        decoches.remove(s.id)
        if choisis[s.jour.texte] == s.id { choisis[s.jour.texte] = nil }
    }
}

/// Vitesse d'un clip : celle choisie, ou plus s'il en faut plus pour qu'il tienne entier dans la durée condensée.
func acceleration(_ s: Souvenir, _ o: Options) -> Double {
    let choisie = Double(o.vitesseVideo) / 10
    guard case .video(let filmee) = s.genre, o.dureeCondensee < Options.bornesDuree.upperBound else { return choisie }
    return max(choisie, Double(filmee) / Double(o.dureeCondensee * 100))
}

/// Temps à l'écran. Un clip plus court que l'option passe en entier.
func dureeMs(_ s: Souvenir, _ o: Options) -> Int {
    switch s.genre {
    case .photo: o.dureePhoto * 100
    case .video(let filmee): min(o.dureeVideo * 100, Int((Double(filmee) / acceleration(s, o)).rounded()))
    }
}
