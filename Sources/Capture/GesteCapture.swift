import Foundation

/// Tap ou appui long. Le film commence dès que le doigt se pose, un tap court le jette : rien du début n'est perdu.
struct GesteCapture {
    enum Action: Equatable { case rien, commencerFilm, prendrePhoto, terminerFilm, jeterFilm }

    static let seuil = 0.3
    static let zoomMax = 8.0

    /// Le doigt qui monte pendant un film zoome : deux fois plus près tous les 90 points, sans compter les premiers, qui tremblent.
    static func zoom(depart: Double, montee: Double) -> Double {
        min(zoomMax, depart * exp2(max(0, montee - 12) / 90))
    }

    private var debut: TimeInterval?
    private var ecriture = false

    mutating func appuyer(a t: TimeInterval) -> Action {
        guard debut == nil, !ecriture else { return .rien }
        debut = t
        return .commencerFilm
    }

    mutating func relacher(a t: TimeInterval) -> Action { lever(a: t, tropCourt: .prendrePhoto) }

    mutating func interrompre(a t: TimeInterval) -> Action { lever(a: t, tropCourt: .jeterFilm) }

    mutating func dureeMaxAtteinte() -> Action { lever(a: .infinity, tropCourt: .rien) }

    mutating func filmEcrit() { ecriture = false }

    private mutating func lever(a t: TimeInterval, tropCourt: Action) -> Action {
        guard let depuis = debut else { return .rien }
        debut = nil
        guard t - depuis >= Self.seuil else { return tropCourt }
        ecriture = true
        return .terminerFilm
    }
}
