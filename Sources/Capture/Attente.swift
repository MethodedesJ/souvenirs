/// Ce qui toucherait à la caméra pendant une prise attend qu'elle soit finie. À n'utiliser que depuis une seule file.
final class Attente {
    private let occupee: () -> Bool
    private var suspens: [() -> Void] = []

    init(occupee: @escaping () -> Bool) { self.occupee = occupee }

    func executer(_ action: @escaping () -> Void) {
        suspens.append(action)
        reprendre()
    }

    /// À appeler chaque fois qu'une prise se termine.
    func reprendre() {
        while !suspens.isEmpty, !occupee() { suspens.removeFirst()() }
    }
}
