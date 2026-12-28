import XCTest
@testable import Souvenirs

final class JourTests: XCTestCase {
    private var reunion: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Indian/Reunion")!
        return c
    }

    private func jour(_ heure: String, fin: Int) -> Jour {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = reunion
        f.timeZone = reunion.timeZone
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return Jour(date: f.date(from: heure)!, calendrier: reunion, finDeJournee: fin)
    }

    func test_fin_de_journee() {
        XCTAssertEqual(jour("2026-12-28 01:59", fin: 2).texte, "2026-12-27")
        XCTAssertEqual(jour("2026-12-28 02:00", fin: 2).texte, "2026-12-28")
        XCTAssertEqual(jour("2027-01-01 00:30", fin: 1).texte, "2026-12-31")
        XCTAssertEqual(jour("2026-12-28 00:00", fin: 0).texte, "2026-12-28")
    }

    func test_mois() {
        XCTAssertEqual(Mois("2026-12")!.suivant.texte, "2027-01")
        XCTAssertEqual(Mois("2027-01")!.precedent.texte, "2026-12")
        XCTAssertEqual(Mois("2026-12")!.titre, "Décembre 2026")
        XCTAssertEqual(Mois("2028-02")!.jours.count, 29)
        XCTAssertLessThan(Mois("2026-12")!, Mois("2027-01")!)
        XCTAssertEqual(Jour("2026-12-28")!.mois, Mois("2026-12")!)
    }

    func test_noms() {
        let lundi = Jour("2026-12-28")!
        XCTAssertEqual(lundi.titre, "Lundi 28")
        XCTAssertEqual(lundi.abrege, "lun")
        XCTAssertEqual(lundi.dateLongue, "28 décembre")
    }

    func test_textes_refuses() {
        for texte in ["2026-13-01", "2026-02-30", "2026-1-1", "2026-12-28-1", "2026-12-+1", "Videos", ""] {
            XCTAssertNil(Jour(texte), texte)
        }
    }
}
