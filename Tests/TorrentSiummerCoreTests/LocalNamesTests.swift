import XCTest
@testable import TorrentSiummerCore

final class LocalNamesTests: XCTestCase {
    func film(_ typed: String, _ italian: String?) -> Title {
        var t = Title(id: "tt0458352", name: "The Devil Wears Prada", isSeries: false, year: 2006); t.typed = typed; t.setLocal(italian); return t
    }
    func testReply() throws {
        let d = Data(#"{"results":{"bindings":[{"id":{"value":"tt1"},"g":{"value":"it"},"l":{"value":"Nome (film 2006)"}},{"id":{"value":"tt1"},"g":{"value":"original"},"l":{"value":"en"}},{"id":{"value":"tt1"},"g":{"value":"original"},"l":{"value":"ja"}}]}}"#.utf8)
        XCTAssertEqual(try Catalog.localNames(from: d), ["tt1": names(["ita": "Nome"], ["eng"])])
        XCTAssertThrowsError(try Catalog.localNames(from: Data("<html>".utf8)))
    }
    func names(_ l: [String: String], _ o: Set<String> = []) -> LocalNames { var n = LocalNames(); n.labels = l; n.original = o; return n }
    func testDeducedLanguage() {
        let prada = names(["ita": "Il diavolo veste Prada", "eng": "The Devil Wears Prada", "spa": "The Devil Wears Prada", "fra": "Le diable s'habille en Prada", "ger": "Der Teufel trägt Prada"], ["eng"])
        for (s, l) in [("il diavolo veste prada", "ita"), ("diavolo veste", "ita"), ("il diav", "ita"), ("der teufel tragt prada", "ger"), ("le diable s'habille", "fra"), ("the devil wears prada", nil), ("prada", nil), ("il", nil), ("tutt'altro", nil)] as [(String, String?)] {
            XCTAssertEqual(prada.language(of: s, name: "The Devil Wears Prada"), l, s)
        }
        XCTAssertNil(names(["ita": "Matrix", "fra": "Matrix", "ger": "Matrix"]).language(of: "matrix", name: "The Matrix"))
        let casa = names(["ita": "La casa di carta", "spa": "La casa de papel", "fra": "La casa de papel", "ger": "Haus des Geldes"], ["spa"])
        XCTAssertEqual(casa.language(of: "la casa di carta", name: "Money Heist"), "ita"); XCTAssertEqual(casa.language(of: "la casa de papel", name: "Money Heist"), "spa")
        XCTAssertEqual(names(["ita": "La grande bellezza", "fra": "La grande bellezza"], ["ita"]).language(of: "la grande bellezza", name: "The Great Beauty"), "ita")
        // Giapponese traslitterato, non spagnolo.
        XCTAssertNil(names(["spa": "Kimi no Na wa.", "ita": "Your Name."]).language(of: "kimi no na wa", name: "Your Name."))
    }
    func testAskedWinsOverDeduced() {
        let n = names(["ita": "Il diavolo veste Prada"], ["eng"])
        func a(_ s: String) -> String? { let q = Query(s); return q.audio(for: film(q.title, nil), n) }
        XCTAssertEqual(a("il diavolo veste prada"), "ita"); XCTAssertEqual(a("the devil wears prada ita"), "ita"); XCTAssertEqual(a("il diavolo veste prada eng"), "eng")
        for s in ["il diavolo veste prada in lingua originale", "il diavolo veste prada audio originale", "il diavolo veste prada in originale", "il diavolo veste prada sub ita", "il diavolo veste prada sub eng"] {
            XCTAssertNil(a(s), s); XCTAssertEqual(Query(s).title, "il diavolo veste prada", s)
        }
        XCTAssertEqual(Query("peccato originale").title, "peccato originale")
        XCTAssertNil(Query("x").audio(for: film("il diavolo veste prada", nil), nil))
        XCTAssertEqual(Query("dark").tags(deduced: "ita").map(\.text), ["Audio italiano, dal titolo"])
        XCTAssertEqual(Query("the devil wears prada ita").localized(film("the devil wears prada", nil), n).shown, "Il diavolo veste Prada")
    }
    func testShown() {
        XCTAssertEqual(film("x", "Il diavolo veste Prada").shown, "Il diavolo veste Prada")
        for n in [nil, "", "The devil wears Prada"] { XCTAssertNil(film("x", n).local); XCTAssertEqual(film("x", n).shown, "The Devil Wears Prada") }
        XCTAssertEqual(Request(title: film("x", "Il diavolo veste Prada"), wanted: .unspecified, mode: .quality, language: "ita").label, "Il diavolo veste Prada (2006)")
    }
    func testMatch() {
        func v(_ t: Title, _ n: String) -> Matcher.Verdict { Matcher(t).verdict(Release(name: n, link: "magnet:?xt=urn:btih:x", size: 9_000_000_000, seeds: 50)) }
        let full = "Il Diavolo Veste Prada (2006) 1080p BluRay ITA ENG"
        XCTAssertEqual(v(film("diavolo veste", "Il diavolo veste Prada"), full), .yes)
        XCTAssertNotEqual(v(film("diavolo veste", nil), full), .yes)
        // Un pezzo del titolo italiano non basta a riconoscere il film.
        XCTAssertNotEqual(v(film("il diavolo", "Il diavolo veste Prada"), "Il Diavolo (2006) 1080p BluRay ITA"), .yes)
    }
    func testOldWatches() throws {
        // Un avviso salvato prima di questa versione non ha il campo.
        var o = try JSONSerialization.jsonObject(with: JSONEncoder().encode(film("x", "Il diavolo veste Prada"))) as! [String: Any]
        XCTAssertNotNil(o.removeValue(forKey: "local"))
        XCTAssertNil(try JSONDecoder().decode(Title.self, from: JSONSerialization.data(withJSONObject: o)).local)
    }
}
