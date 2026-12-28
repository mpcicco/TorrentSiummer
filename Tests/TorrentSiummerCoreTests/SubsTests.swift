import XCTest
@testable import TorrentSiummerCore

final class SubsTests: XCTestCase {
    func r(_ n: String, gb: Double = 9, seeds: Int = 50) -> Release { Release(name: n, link: "magnet:?xt=urn:btih:x", size: Int64(gb * 1e9), seeds: seeds) }

    func testQuery() {
        for s in ["parasite sub ita", "parasite sub-ita", "parasite subita", "parasite ita sub", "parasite con sottotitoli in italiano", "parasite sottotitoli italiano", "Parasite SUB ITA", "parasite sottotitolato in italiano"] {
            let q = Query(s); XCTAssertEqual(q.title.lowercased(), "parasite", s); XCTAssertTrue(q.subsIta, s); XCTAssertNil(q.language, s)
        }
        for s in ["dark s2 sub ita", "dark sub ita s2"] { let q = Query(s); XCTAssertEqual(q.title, "dark", s); XCTAssertEqual(q.wanted, .seasons([2]), s); XCTAssertTrue(q.subsIta, s) }
        XCTAssertEqual(Query("nosferatu 1922 sub ita").title, "nosferatu 1922")
        XCTAssertEqual(Query("titolo ita").language, "ita")
        for s in ["titolo ita", "subway", "sub zero", "suburra", "das boot sub"] { XCTAssertFalse(Query(s).subsIta, s) }
    }
    func testTags() {
        func tags(_ s: String) -> [String] { Query(s).tags.map { ($0.asked ? "*" : "") + $0.text } }
        XCTAssertEqual(tags("parasite"), ["Audio originale"]); XCTAssertEqual(tags(""), [])
        XCTAssertEqual(tags("parasite ita"), ["*Audio italiano"])
        XCTAssertEqual(tags("parasite sub ita"), ["Audio originale", "*Sottotitoli in italiano"])
        XCTAssertEqual(tags("parasite sub eng"), ["Audio originale", "*Sottotitoli in inglese, di solito inclusi"]); XCTAssertEqual(Query("parasite sub eng").title, "parasite")
        XCTAssertEqual(tags("dark ita sub ita s2"), ["*Audio italiano", "*Sottotitoli in italiano", "*Stagione 2"]); XCTAssertEqual(Query("dark ita s2").title, "dark")
        XCTAssertEqual(tags("dark s1-3 sub ita"), ["Audio originale", "*Sottotitoli in italiano", "*Stagioni 1-3"])
        XCTAssertEqual(tags("dark s2e5"), ["Audio originale", "*Stagione 2, episodio 5"]); XCTAssertEqual(tags("dark tutte"), ["Audio originale", "*Tutte le stagioni"])
        XCTAssertEqual(tags("parasite audio ita"), ["*Audio italiano"]); XCTAssertEqual(tags("parasite sub"), ["Audio originale"])
        XCTAssertEqual(Query("titolo en sub").title, "titolo"); XCTAssertEqual(Query("the english patient").title, "the english patient")
    }
    func testNames() {
        for n in ["Film (1994) 1080p H265 ita eng AC3 5.1 sub ita eng Licdom.mkv", "Film (2024) AC3 5.1 ITA.ENG 1080p sub ita.eng", "Film (1968) ITA.ENG 2160p sub NUita.eng", "Film (1999) 1080p AAC ITA ENG SUB ENG ITA", "Film 1927 Eng Ger Ita Subs 1080p", "Film.2019.1080p.SubITA.x264", "Film 2019 1080p KOR [Sub-Ita]", "Film 2019 1080p Multisub Ita Eng"] { XCTAssertEqual(r(n).subsIta, .declared, n) }
        for n in ["Film 2024 1080p Ita Eng AC3 5.1 Multisub x", "Film 1997 Eng Ita Spa Multi-Subs 1080p", "Serie S01e09 [1080p Ita Eng Spa SubS]", "Serie S01e09 [1080p Ita Eng Spa h265 10bit SubS]", "Film (2019) [1080p ITA-KOR DTS-AC3 SUBS]", "Film 2020 1080p MultiSubs MKV", "Serie (1080p)(MultiSUB)", "Film 2010 1080p ITA ENG SUBS"] { XCTAssertEqual(r(n).subsIta, .multi, n) }
        for n in ["Film 1994 1080p DTS multisub GER HUN", "Serie.S01E04.iTALiAN.SWESUB.1080p", "Film (2013) 1080p x264 ITA - Sub ENG - G", "Film 2020 1080p ITA ENG", "Film 2020 ITA AC3 ENG SUBS 1080p", "Film 2020 1080p MULTi", "Suburra 2015 1080p", "Film 2020 1080p x264 MSubs"] { XCTAssertEqual(r(n).subsIta, .unknown, n) }
    }
    func testPreference() {
        var t = Title(id: "x", name: "Film", isSeries: false, year: 2019); t.country = "South Korea"; t.runtime = 120
        func pick(_ rs: [Release], _ m: Mode = .quality, subs: Bool = true) -> Plan? {
            let p = Picker(title: t, mode: m, language: nil, subsIta: subs)
            if case .found(let x) = p.describeSubs(p.pickMovie(rs)) { return x }; return nil
        }
        let uhd = r("Film 2019 2160p BluRay REMUX", gb: 60), sub = r("Film 2019 1080p Ita Kor sub ita eng"), multi = r("Film 2019 1080p BluRay MultiSubs"), few = r("Film 2019 1080p WEB-DL kor sub ita", seeds: 2), dub = r("Film 2019 1080p ITA sub ita")
        XCTAssertEqual(pick([uhd, sub, multi], subs: false)?.releases, [uhd]); XCTAssertNil(pick([uhd], subs: false)?.subsNote)
        for m in Mode.allCases { XCTAssertEqual(pick([uhd, sub, multi], m)?.releases, [sub]); XCTAssertEqual(pick([uhd, multi, few, dub], m)?.releases, [multi]) }
        XCTAssertEqual(pick([uhd, sub])?.subsNote, "Con sottotitoli in italiano")
        XCTAssertEqual(pick([uhd, few])?.releases, [uhd]); XCTAssertTrue(pick([uhd])!.subsNote!.contains("non garantiti"))
    }
    func testSeriesAndSavedRequests() throws {
        var t = Title(id: "x", name: "Serie", isSeries: true, year: 2020); t.country = "Germany"; t.runtime = 50; t.episodes = [1: [1, 2]]
        let pack = r("Serie S01 2160p BluRay REMUX", gb: 80), eps = [1, 2].map { r("Serie S01E0\($0) 1080p WEB-DL ger sub ita", gb: 3) }
        for m in Mode.allCases {
            guard case .found(let a) = Picker(title: t, mode: m, language: nil, subsIta: true).pickSeason([pack] + eps, 1) else { return XCTFail() }
            XCTAssertEqual(a.releases, eps); XCTAssertEqual(a.notes, ["Episodi singoli: sottotitoli migliori del pacchetto"])
        }
        // Gli avvisi salvati dalle versioni precedenti non hanno il campo.
        var o = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Request(title: t, wanted: .seasons([1]), mode: .quality, language: nil))) as! [String: Any]
        o.removeValue(forKey: "subsIta")
        XCTAssertNil(try JSONDecoder().decode(Request.self, from: JSONSerialization.data(withJSONObject: o)).subsIta)
    }
}
