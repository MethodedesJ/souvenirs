import Foundation

struct Souvenir: Identifiable, Hashable {
    enum Genre: Hashable { case photo, video(dureeMs: Int) }

    /// Heure de prise en millisecondes.
    let id: String
    let jour: Jour
    let genre: Genre
    let fichier: URL

    var estVideo: Bool { genre != .photo }
    var prisLe: Date { Date(timeIntervalSince1970: Double(id)! / 1000) }
}

extension Souvenir: Comparable {
    static func < (a: Souvenir, b: Souvenir) -> Bool { UInt64(a.id)! < UInt64(b.id)! }
}

extension Souvenir {
    /// Lit « 1798445730123.heic » ou « 1798445741870_1000.mov ». Tout autre nom n'est pas un souvenir.
    init?(nom: String, jour: Jour, dossier: URL) {
        let parties = nom.split(separator: ".", omittingEmptySubsequences: false)
        guard parties.count == 2 else { return nil }
        let nombres = parties[0].split(separator: "_", omittingEmptySubsequences: false).map { UInt64($0) }
        guard let heure = nombres[0] else { return nil }
        switch (parties[1], nombres.count) {
        case ("heic", 1), ("jpg", 1):
            genre = .photo
        case ("mov", 2), ("mp4", 2):
            guard let duree = nombres[1] else { return nil }
            genre = .video(dureeMs: Int(duree))
        default:
            return nil
        }
        id = String(heure)
        self.jour = jour
        fichier = dossier.appending(path: nom)
    }
}

/// Les fichiers des souvenirs. Un dossier par jour, aucun index : perdre `coches.json` ne perd aucun souvenir.
final class Bibliotheque: @unchecked Sendable {
    private let racine: URL
    private let disque = FileManager.default

    init(racine: URL) throws {
        self.racine = racine
        for reste in (try? disque.contentsOfDirectory(at: racine.appending(path: ".tmp"), includingPropertiesForKeys: nil)) ?? [] {
            try? disque.removeItem(at: reste)
        }
        for nom in [".tmp", "Videos"] {
            try disque.createDirectory(at: racine.appending(path: nom), withIntermediateDirectories: true)
        }
    }

    func charger() throws -> [Jour: [Souvenir]] {
        var parJour: [Jour: [Souvenir]] = [:]
        for nom in try disque.contentsOfDirectory(atPath: racine.path) {
            guard let jour = Jour(nom) else { continue }
            let souvenirs = duJour(jour)
            if !souvenirs.isEmpty { parJour[jour] = souvenirs }
        }
        return parJour
    }

    /// Adresse d'un fichier en cours d'écriture. Même volume que les souvenirs : l'ajout est un déplacement, entier ou absent.
    func temporaire(_ suffixe: String) -> URL {
        racine.appending(path: ".tmp/\(UUID().uuidString).\(suffixe)")
    }

    func ajouter(_ temporaire: URL, genre: Souvenir.Genre, prisLe: Date, jour: Jour) throws -> Souvenir {
        let dossier = self.dossier(jour)
        try disque.createDirectory(at: dossier, withIntermediateDirectories: true)
        let pris = Set(duJour(jour).map(\.id))
        var heure = UInt64((prisLe.timeIntervalSince1970 * 1000).rounded())
        while pris.contains(String(heure)) { heure += 1 }

        var nom = String(heure)
        if case .video(let duree) = genre { nom += "_\(duree)" }
        let souvenir = Souvenir(id: String(heure), jour: jour, genre: genre,
                                fichier: dossier.appending(path: "\(nom).\(temporaire.pathExtension)"))
        try disque.moveItem(at: temporaire, to: souvenir.fichier)
        return souvenir
    }

    func supprimer(_ souvenir: Souvenir) throws { try disque.removeItem(at: souvenir.fichier) }

    func lireCoches() -> Coches {
        (try? JSONDecoder().decode(Coches.self, from: Data(contentsOf: fichierCoches))) ?? Coches()
    }

    func ecrireCoches(_ coches: Coches) throws {
        try JSONEncoder().encode(coches).write(to: fichierCoches, options: .atomic)
    }

    /// Dernière vidéo créée pour ce mois.
    func video(de mois: Mois) -> URL { racine.appending(path: "Videos/\(mois.texte).mp4") }

    private var fichierCoches: URL { racine.appending(path: "coches.json") }
    private func dossier(_ jour: Jour) -> URL { racine.appending(path: jour.texte) }

    private func duJour(_ jour: Jour) -> [Souvenir] {
        let dossier = self.dossier(jour)
        return ((try? disque.contentsOfDirectory(atPath: dossier.path)) ?? [])
            .compactMap { Souvenir(nom: $0, jour: jour, dossier: dossier) }
            .sorted()
    }
}
