import Foundation

extension Calendar {
    /// Un iPhone réglé sur un autre calendrier garde les mêmes dossiers.
    static var gregorien: Calendar { Calendar(identifier: .gregorian) }

    fileprivate static let neutre: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
}

struct Jour: Hashable, Comparable {
    let annee: Int, numeroMois: Int, numero: Int

    fileprivate init(_ mois: Mois, _ numero: Int) {
        (annee, numeroMois, self.numero) = (mois.annee, mois.numero, numero)
    }

    /// Lit « 2026-12-28 », rien d'autre.
    init?(_ texte: String) {
        guard let mois = Mois(String(texte.prefix(7))), let numero = Int(texte.suffix(2)),
              (1...mois.nombreDeJours).contains(numero) else { return nil }
        self.init(mois, numero)
        guard self.texte == texte else { return nil }
    }

    /// Avant `finDeJournee` heures, on est encore la veille.
    init(date: Date, calendrier: Calendar, finDeJournee: Int) {
        let veille = calendrier.component(.hour, from: date) < finDeJournee
        let retenue = veille ? calendrier.date(byAdding: .day, value: -1, to: date)! : date
        let c = calendrier.dateComponents([.year, .month, .day], from: retenue)
        (annee, numeroMois, numero) = (c.year!, c.month!, c.day!)
    }

    var texte: String { mois.texte + String(format: "-%02d", numero) }
    var mois: Mois { Mois(annee, numeroMois) }

    var titre: String { "\(jourDeSemaine.capitalized) \(numero)" }
    var abrege: String { String(jourDeSemaine.prefix(3)) }
    var dateLongue: String { "\(numero) \(Mois.noms[numeroMois - 1])" }

    private var jourDeSemaine: String {
        let date = Calendar.neutre.date(from: DateComponents(year: annee, month: numeroMois, day: numero))!
        return ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"][Calendar.neutre.component(.weekday, from: date) - 1]
    }

    static func < (a: Jour, b: Jour) -> Bool { (a.annee, a.numeroMois, a.numero) < (b.annee, b.numeroMois, b.numero) }
}

struct Mois: Hashable, Comparable {
    let annee: Int, numero: Int

    static let noms = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]

    fileprivate init(_ annee: Int, _ numero: Int) { (self.annee, self.numero) = (annee, numero) }

    init?(_ texte: String) {
        guard let annee = Int(texte.prefix(4)), let numero = Int(texte.suffix(2)), (1...12).contains(numero) else { return nil }
        self.init(annee, numero)
        guard self.texte == texte else { return nil }
    }

    var texte: String { String(format: "%04d-%02d", annee, numero) }
    var titre: String { "\(Mois.noms[numero - 1].capitalized) \(annee)" }
    var precedent: Mois { numero == 1 ? Mois(annee - 1, 12) : Mois(annee, numero - 1) }
    var suivant: Mois { numero == 12 ? Mois(annee + 1, 1) : Mois(annee, numero + 1) }
    var jours: [Jour] { (1...nombreDeJours).map { Jour(self, $0) } }

    fileprivate var nombreDeJours: Int {
        let premier = Calendar.neutre.date(from: DateComponents(year: annee, month: numero, day: 1))!
        return Calendar.neutre.range(of: .day, in: .month, for: premier)!.count
    }

    static func < (a: Mois, b: Mois) -> Bool { (a.annee, a.numero) < (b.annee, b.numero) }
}
