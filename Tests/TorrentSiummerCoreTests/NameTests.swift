import XCTest
@testable import TorrentSiummerCore

/// Schemi presi da nomi di torrent veri.
final class NameTests: XCTestCase {
    func r(_ n: String) -> Release { Release(name: n, link: "magnet:?xt=urn:btih:x", size: 8_000_000_000, seeds: 50) }
    func film(_ n: String, _ y: Int, rivals: [Int]? = [], typed: String? = nil) -> Title { var t = Title(id: "x", name: n, isSeries: false, year: y); t.rivals = rivals; t.typed = typed; t.runtime = 100; t.country = "United States"; return t }
    func serie(_ n: String, _ y: Int, rivals: [Int] = [], years: [Int: Int] = [:]) -> Title { var t = Title(id: "x", name: n, isSeries: true, year: y); t.rivals = rivals; t.seasonYears = years; t.country = "United States"; return t }
    func yes(_ t: Title, _ names: [String], line: UInt = #line) { for n in names { XCTAssertEqual(Matcher(t).verdict(r(n)), .yes, n, line: line) } }
    func notYes(_ t: Title, _ names: [String], line: UInt = #line) { for n in names { XCTAssertNotEqual(Matcher(t).verdict(r(n)), .yes, n, line: line) } }

    func testMovies() {
        yes(film("Nosferatu", 1922, rivals: [2024]), ["NOSFERATU_(1922)_[1080p]_BluRay", "Nosfertu.1922.1080p.BluRay", "1922 Nosferatu 1080p", "Nosferatu DC (1922) 1080p", "Nosferatu - Il vampiro (1922) 1080p ita",
            "www.sito.org    -    Nosferatu 1922 1080p", "[ Sito.cc ] Nosferatu (1922) 1080p", "诺斯费拉图4：吸血鬼[字幕].Nosferatu.1922.2160p", "F. W. Murnau's Nosferatu (1922) - Restored 1080p", "O Vampiro 1922 Nosferatu 1080p", "Nosferatu Open Matte V2 1922 1080p"])
        notYes(film("Nosferatu", 1922, rivals: [2024]), ["Nosferatu.2024.1080p", "Nosferatu 1080p", "Nosferatu Collection 1922 1080p", "Nosferatu (1922-2024) 1080p", "Rifftrax - Nosferatu (1922) 1080p", "Nosferatu 1922 S01E01 1080p"])
        yes(film("Nosferatu", 1922), ["Nosferatu 1080p BluRay"])
        notYes(film("Nosferatu", 1922, rivals: nil), ["Nosferatu 1080p BluRay"])
    }
    func testHyphenatedTranslation() {
        yes(film("Fight Club", 1999), ["Klub Rvacu-Fight.Club.1999.CZ.EN.2160p.mkv"]); notYes(film("Fight Club", 1999), ["Klub Rvacu-Fight.Club.2.1999.2160p.mkv"])
    }
    func testNumbersInTitle() {
        yes(film("Blade Runner 2049", 2017), ["Blade Runner 2049 2017 1080p", "Blade.Runner.2049.2017.2160p"])
        yes(film("1917", 2019), ["1917 2019 1080p", "1917. 1917 (2019) BDRip 1080p"])
        yes(film("2001: A Space Odyssey", 1968), ["2001 - Odissea Nello Spazio - A Space Odyssey (1968) 2160p", "2001 A Space Odyssey 1968  (2160p x265 10bit S90 Joy)"])
        yes(film("Seven", 1995), ["Se7en.1995.REMASTERED.1080p", "Seven - Se7en (1995) 1080p"])
        notYes(film("Kill Bill: Vol. 1", 2003), ["Kill Bill Vol. 2 2004 1080p", "Kill Bill Vol 1 And 2 2003,2004 1080p"])
        yes(film("Dead Reckoning Part One", 2023), ["Dead Reckoning 2023 1080p", "Dead.Reckoning.Part.1.2023.1080p"])
    }
    func testShortTitlesNeedTheCatalog() {
        notYes(film("Up", 2009), ["Up in the Air (2009) 1080p", "Fired Up 2009 1080p"]); yes(film("Up", 2009), ["Up (2009) 1080p", "Up 2009 3D 1080p"])
        notYes(film("Her", 2013), ["The Disappearance of Eleanor Rigby: Her (2013) 1080p"])
        var t = film("Glass Onion", 2022); let n = "Glass.Onion.A.Knives.Out.Mystery.2022.1080p.WEB"
        XCTAssertEqual(Matcher(t).verdict(r(n)), .unsure); t.aliases = ["glass onion a knives out mystery"]; yes(t, [n])
        t.aliases = nil; t.strangers = ["glass onion a knives out mystery"]; XCTAssertEqual(Matcher(t).verdict(r(n)), .no)
    }
    func testSeries() {
        let t = serie("The Office", 2005, rivals: [2001, 2024])
        yes(t, ["The Office U.S. - Season 3 1080p", "The Office (US) (2005) Season 3 S03 1080p", "TheOffice.S03.1080p", "The Office Season Three 1080p", "The Office Season 10 1080p", "The Office Season 04 S04  (1080p BluRay)", "[Gruppo] The Office S03 1080p"])
        notYes(t, ["The Office UK S01 1080p", "The Office 2024 S01 1080p", "The Office Australia S01 1080p", "Bad Office S01 1080p"])
        yes(serie("The Boys", 2019, rivals: [2021], years: [5: 2026]), ["The Boys S05 Season 5 2026 1080p"])
        yes(serie("Agents of S.H.I.E.L.D.", 2013), ["Marvel's Agents of S.H.I.E.L.D. S01 1080p", "Agents of SHIELD S01 1080p"])
        yes(serie("House of the Dragon", 2022), ["Ród Smoka - House of the Dragon 2022-2024 [S01-02] 1080p"])
        XCTAssertEqual(r("Titolo Second Season 1080p").content, .seasons(2...2)); XCTAssertEqual(r("Titolo 2 stagione 1080p").content, .seasons(2...2))
    }
    func testTechnicalData() {
        XCTAssertEqual(r("Film.2020.FullHD.BluRay").resolution, 1080); XCTAssertEqual(r("Film 2020 1920x800 BluRay").resolution, 1080); XCTAssertEqual(r("Film 2020 BDRip1080p24fps").resolution, 1080)
        XCTAssertEqual(r("Film 2020 1080p ita sub eng").languages, ["ita"]); XCTAssertEqual(r("Film 2020 1080p EN NL Subs").languages, [])
        XCTAssertEqual(r("Film 2020 2160p HEVC REMUX-Fra").languages, []); XCTAssertEqual(r("Film.2020.1080p.5xRus.2xEng").languages, ["rus", "eng"])
        XCTAssertTrue(r("Film 1988 1080p EN-JP WEB-DL").languages.contains("jpn")); XCTAssertEqual(r("Film (2000) (1080p x265).[EN5.1+ZH5.1+CZ].REMUX").languages, ["eng", "chi", "cze"])
        XCTAssertEqual(r("Serie S02E10 So chi è stato 1080p ITA ENG").languages, ["ita", "eng"]); XCTAssertEqual(r("Film.1994.1080p.BluRay-GRP [French BD]").languages, [])
        XCTAssertFalse(r("Serie.S02E10.HDTV.1080i.x264-GRP.ts").isCam); XCTAssertTrue(r("Film.2024.1080p.TS.x264.mkv").isCam)
        XCTAssertFalse(r("Film 1979 MULTi TC UHD BluRay 2160p").isCam); XCTAssertTrue(r("Film 2024 1080p HDTC").isCam)
        XCTAssertFalse(r("Film 1922 COMPLETE Bluray BDrip 1080p x265").isUnplayable); XCTAssertTrue(r("Film 2023 2160p COMPLETE BLURAY").isUnplayable)
        XCTAssertTrue(r("Film 2020 1080p x265 - Downloader.exe").isUnplayable)
        let p = Picker(title: film("Film", 2020), mode: .quality, language: nil)
        func big(_ n: String, _ gb: Double) -> Bool { p.acceptable(Release(name: n, link: "x", size: Int64(gb * 1e9), seeds: 9)) }
        XCTAssertTrue(big("Film (2020).mkv", 20)); XCTAssertFalse(big("Film (2020).mkv", 5)); XCTAssertFalse(big("Film 2020 2xDVD", 20))
    }
}
