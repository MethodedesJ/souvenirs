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
    let maintenant: () -> Date

    init(bibliotheque: Bibliotheque, magasin: MagasinOptions, photos: CopiePhotos? = nil, maintenant: @escaping () -> Date = Date.init) {
        self.bibliotheque = bibliotheque
        self.magasin = magasin
        self.photos = photos
        self.maintenant = maintenant
        options = magasin.lire()
        coches = bibliotheque.lireCoches()
    }

    /// À part de l'ouverture, pour que la caméra n'attende pas la lecture de tous les souvenirs.
    func charger() async {
        do {
            let lus = try await Task.detached { [bibliotheque] in try bibliotheque.charger() }.value
            // Un souvenir a pu être pris pendant la lecture.
            parJour.merge(lus) { pris, lus in Set(pris).union(lus).sorted() }
        } catch {
            message = Message(titre: "Souvenirs illisibles", texte: "Ferme l'app et rouvre-la. \(error.localizedDescription)")
            return
        }
        // Les copies ratées, ou coupées par la fermeture de l'app.
        guard options.copieDansPhotos else { return }
        let presents = parJour.values.joined().filter { magasin.copiesEnAttente.contains($0.id) }.sorted()
        magasin.copiesEnAttente = Set(presents.map(\.id))
        presents.forEach(copier)
    }

    var aujourdhui: Jour { Jour(date: maintenant(), calendrier: .gregorien, finDeJournee: options.finDeJournee) }

    /// Du premier mois qui a un souvenir au mois en cours.
    var mois: ClosedRange<Mois> {
        let courant = aujourdhui.mois
        return min(parJour.keys.min()?.mois ?? courant, courant)...max(parJour.keys.max()?.mois ?? courant, courant)
    }

    func temporaire(_ suffixe: String) -> URL { bibliotheque.temporaire(suffixe) }
    /// La même chose, utilisable hors de l'écran principal.
    var adresses: @Sendable (String) -> URL { { [bibliotheque] in bibliotheque.temporaire($0) } }
    func video(de mois: Mois) -> URL { bibliotheque.video(de: mois) }

    @discardableResult
    func ajouter(_ temporaire: URL, genre: Souvenir.Genre, prisLe: Date) throws -> Souvenir {
        let jour = Jour(date: prisLe, calendrier: .gregorien, finDeJournee: options.finDeJournee)
        let souvenir = try bibliotheque.ajouter(temporaire, genre: genre, prisLe: prisLe, jour: jour)
        parJour[jour, default: []].append(souvenir)
        parJour[jour]!.sort()
        if options.copieDansPhotos { copier(souvenir) }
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

    /// Les jours qui ont un souvenir, du plus ancien au plus récent.
    func jours(de mois: Mois) -> [Jour] { parJour.keys.filter { $0.mois == mois }.sorted() }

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

    private func copier(_ s: Souvenir) {
        magasin.copiesEnAttente.insert(s.id)
        copier(s.fichier, video: s.estVideo, prisLe: s.prisLe) { [magasin] in magasin.copiesEnAttente.remove(s.id) }
    }

    @discardableResult
    private func copier(_ fichier: URL, video: Bool, prisLe: Date, faite: @escaping () -> Void = {}) -> Task<Bool, Never> {
        let precedente = copie
        let nouvelle = Task<Bool, Never> {
            _ = await precedente?.value
            guard let photos else { return false }
            do {
                try await photos.enregistrer(fichier, video: video, prisLe: prisLe)
                faite()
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
