import Foundation
import Observation

/// État partagé par les écrans : souvenirs, coches, options.
@MainActor @Observable
final class Journal {
    var options: Options { didSet { magasin.ecrire(options) } }
    private(set) var parJour: [Jour: [Souvenir]] = [:]
    /// Message à montrer à Mathis, dans une fenêtre.
    var probleme: String?

    private var coches: Coches
    private let bibliotheque: Bibliotheque
    private let magasin: MagasinOptions
    private let maintenant: () -> Date

    init(bibliotheque: Bibliotheque, magasin: MagasinOptions, maintenant: @escaping () -> Date = Date.init) {
        self.bibliotheque = bibliotheque
        self.magasin = magasin
        self.maintenant = maintenant
        options = magasin.lire()
        coches = bibliotheque.lireCoches()
        do {
            parJour = try bibliotheque.charger()
        } catch {
            probleme = "Tes souvenirs n'ont pas pu être lus. Ferme l'app et rouvre-la. \(error.localizedDescription)"
        }
    }

    var aujourdhui: Jour { Jour(date: maintenant(), calendrier: .gregorien, finDeJournee: options.finDeJournee) }

    /// Du premier mois qui a un souvenir au mois en cours.
    var mois: ClosedRange<Mois> {
        let courant = aujourdhui.mois
        return min(parJour.keys.min()?.mois ?? courant, courant)...max(parJour.keys.max()?.mois ?? courant, courant)
    }

    func temporaire(_ suffixe: String) -> URL { bibliotheque.temporaire(suffixe) }
    func video(de mois: Mois) -> URL { bibliotheque.video(de: mois) }

    @discardableResult
    func ajouter(_ temporaire: URL, genre: Souvenir.Genre, prisLe: Date) throws -> Souvenir {
        let jour = Jour(date: prisLe, calendrier: .gregorien, finDeJournee: options.finDeJournee)
        let souvenir = try bibliotheque.ajouter(temporaire, genre: genre, prisLe: prisLe, jour: jour)
        parJour[jour, default: []].append(souvenir)
        parJour[jour]!.sort { UInt64($0.id)! < UInt64($1.id)! }
        return souvenir
    }

    func supprimer(_ s: Souvenir) throws {
        try bibliotheque.supprimer(s)
        parJour[s.jour]?.removeAll { $0 == s }
        if parJour[s.jour]?.isEmpty == true { parJour[s.jour] = nil }
        coches.oublier(s)
        garderCoches()
    }

    func basculer(_ s: Souvenir) {
        coches.basculer(s, parmi: parJour[s.jour] ?? [], mode: options.souvenirsGardes)
        garderCoches()
    }

    func estCoche(_ s: Souvenir) -> Bool {
        coches.contient(s, parmi: parJour[s.jour] ?? [], mode: options.souvenirsGardes)
    }

    /// Du premier jour qui a un souvenir jusqu'à aujourd'hui, jours vides compris.
    func jours(de mois: Mois) -> [Jour] {
        let avecSouvenir = parJour.keys.filter { $0.mois == mois }
        let aujourdhui = self.aujourdhui
        let debut = avecSouvenir.min() ?? aujourdhui
        let fin = max(aujourdhui, avecSouvenir.max() ?? aujourdhui)
        return mois.jours.filter { debut <= $0 && $0 <= fin }
    }

    func retenus(_ mois: Mois) -> [Souvenir] {
        jours(de: mois).flatMap { parJour[$0] ?? [] }.filter(estCoche)
    }

    func resume(_ mois: Mois) -> String {
        let retenus = self.retenus(mois)
        guard !retenus.isEmpty else { return "Aucun souvenir coché" }
        let total = retenus.reduce(0) { $0 + dureeMs($1, options) }
        return "\(retenus.count) souvenir\(retenus.count > 1 ? "s" : ""), \(secondes((total + 50) / 100))"
    }

    private func garderCoches() {
        do {
            try bibliotheque.ecrireCoches(coches)
        } catch {
            probleme = "Tes coches n'ont pas pu être enregistrées. \(error.localizedDescription)"
        }
    }
}
