import Foundation
import Observation

/// État partagé par les écrans : souvenirs, coches, options.
@MainActor @Observable
final class Journal {
    var options: Options { didSet { magasin.ecrire(options) } }
    private(set) var parJour: [Jour: [Souvenir]] = [:]
    /// Fenêtre à montrer sur l'écran du dessus.
    var message: Message?
    /// La dernière copie vers Photos. Elles passent une par une : deux à la fois créeraient deux albums.
    private(set) var copie: Task<Bool, Never>?

    private var coches: Coches
    private let bibliotheque: Bibliotheque
    private let magasin: MagasinOptions
    private let photos: CopiePhotos?
    private let maintenant: () -> Date

    init(bibliotheque: Bibliotheque, magasin: MagasinOptions, photos: CopiePhotos? = nil, maintenant: @escaping () -> Date = Date.init) {
        self.bibliotheque = bibliotheque
        self.magasin = magasin
        self.photos = photos
        self.maintenant = maintenant
        options = magasin.lire()
        coches = bibliotheque.lireCoches()
        do {
            parJour = try bibliotheque.charger()
        } catch {
            message = Message(titre: "Souvenirs illisibles", texte: "Ferme l'app et rouvre-la. \(error.localizedDescription)")
        }
    }

    var aujourdhui: Jour { Jour(date: maintenant(), calendrier: .gregorien, finDeJournee: options.finDeJournee) }

    /// Du premier mois qui a un souvenir au mois en cours.
    var mois: ClosedRange<Mois> {
        let courant = aujourdhui.mois
        return min(parJour.keys.min()?.mois ?? courant, courant)...max(parJour.keys.max()?.mois ?? courant, courant)
    }

    func temporaire(_ suffixe: String) -> URL { bibliotheque.temporaire(suffixe) }
    /// La même chose, utilisable depuis la file de la caméra.
    func adresseTemporaire(_ suffixe: String) -> @Sendable () -> URL {
        { [bibliotheque] in bibliotheque.temporaire(suffixe) }
    }
    func video(de mois: Mois) -> URL { bibliotheque.video(de: mois) }

    @discardableResult
    func ajouter(_ temporaire: URL, genre: Souvenir.Genre, prisLe: Date) throws -> Souvenir {
        let jour = Jour(date: prisLe, calendrier: .gregorien, finDeJournee: options.finDeJournee)
        let souvenir = try bibliotheque.ajouter(temporaire, genre: genre, prisLe: prisLe, jour: jour)
        parJour[jour, default: []].append(souvenir)
        parJour[jour]!.sort { UInt64($0.id)! < UInt64($1.id)! }
        if options.copieDansPhotos { copier(souvenir.fichier, video: souvenir.estVideo, prisLe: prisLe) }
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

    /// Vrai si la vidéo du mois est bien arrivée dans Photos.
    func copierVideo(de mois: Mois) async -> Bool {
        await copier(video(de: mois), video: true, prisLe: maintenant()).value
    }

    func premiereFois(_ cle: String) -> Bool { magasin.premiereFois(cle) }

    @discardableResult
    private func copier(_ fichier: URL, video: Bool, prisLe: Date) -> Task<Bool, Never> {
        let precedente = copie
        let nouvelle = Task<Bool, Never> {
            _ = await precedente?.value
            guard let photos else { return false }
            do {
                try await photos.enregistrer(fichier, video: video, prisLe: prisLe)
                return true
            } catch ErreurPhotos.refuse {
                if premiereFois("photos") {
                    message = Message(titre: "Copie dans Photos", texte: "Souvenirs n'a pas accès à Photos. Tes souvenirs restent dans l'app, sans copie.", reglages: true)
                }
            } catch {
                message = Message(titre: "Copie dans Photos", texte: "La copie a échoué, l'original est bien dans l'app. \(error.localizedDescription)")
            }
            return false
        }
        copie = nouvelle
        return nouvelle
    }

    private func garderCoches() {
        do {
            try bibliotheque.ecrireCoches(coches)
        } catch {
            message = Message(titre: "Coches non enregistrées", texte: error.localizedDescription)
        }
    }
}
