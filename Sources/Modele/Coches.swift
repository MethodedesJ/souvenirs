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

/// Temps à l'écran. Un clip plus court que l'option passe en entier.
func dureeMs(_ s: Souvenir, _ o: Options) -> Int {
    switch s.genre {
    case .photo: o.dureePhoto * 100
    case .video(let filmee): min(o.dureeVideo * 100, filmee * 10 / o.vitesseVideo)
    }
}
