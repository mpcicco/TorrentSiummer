import XCTest
@testable import TorrentSiummerCore

final class Tests: XCTestCase {
    func r(_ n: String, _ gb: Double = 8, _ seeds: Int = 100) -> Release { Release(name: n, link: "magnet:?xt=urn:btih:" + String(format: "%040x", abs(n.hashValue)), size: Int64(gb * 1e9), seeds: seeds) }
    func film(_ n: String, _ y: Int, country: String = "United States", daysAgo: Double = 2000) -> Title {
        var t = Title(id: "x", name: n, isSeries: false, year: y); t.country = country; t.released = Date().addingTimeInterval(-daysAgo * 86400); t.runtime = 120; return t
    }
    func serie(_ n: String, _ e: [Int: [Int]] = [1: [1, 2], 2: [1, 2, 3]]) -> Title {
        var t = Title(id: "x", name: n, isSeries: true, year: 2022); t.country = "United States"; t.runtime = 35; t.episodes = e; return t
    }
    func pick(_ t: Title, _ m: Mode = .quality, _ l: String? = nil) -> Picker { Picker(title: t, mode: m, language: l) }
    func names(_ o: Outcome) -> [String]? { if case .found(let p) = o { return p.releases.map(\.name) }; return nil }

    func testQuery() {
        XCTAssertEqual(Query("the bear s2"), Query(title: "the bear", wanted: .seasons([2])))
        XCTAssertEqual(Query("The Bear stagione 2 ita"), Query(title: "The Bear", wanted: .seasons([2]), language: "ita"))
        XCTAssertEqual(Query("the bear s1-3"), Query(title: "the bear", wanted: .seasons([1, 2, 3])))
        XCTAssertEqual(Query("the bear s1 s3"), Query(title: "the bear", wanted: .seasons([1, 3])))
        XCTAssertEqual(Query("the bear stagioni 1 e 2"), Query(title: "the bear", wanted: .seasons([1, 2])))
        XCTAssertEqual(Query("the bear s02e05"), Query(title: "the bear", wanted: .episodes(season: 2, [5])))
        XCTAssertEqual(Query("the bear s2e5-7"), Query(title: "the bear", wanted: .episodes(season: 2, [5, 6, 7])))
        XCTAssertEqual(Query("the bear stagione 2 episodio 5"), Query(title: "the bear", wanted: .episodes(season: 2, [5])))
        XCTAssertEqual(Query("the bear 2x05"), Query(title: "the bear", wanted: .episodes(season: 2, [5])))
        XCTAssertEqual(Query("the bear tutte"), Query(title: "the bear", wanted: .allSeasons))
        XCTAssertEqual(Query("ocean's 11"), Query(title: "ocean's 11"))
        XCTAssertEqual(Query("dune in italiano"), Query(title: "dune", language: "ita"))
        XCTAssertEqual(Query("ita"), Query(title: "ita"))
    }
    func testParse() {
        let a = r("Dune.Part.Two.2024.2160p.UHD.BluRay.REMUX.DV.HDR.HEVC-X")
        XCTAssertEqual(a.resolution, 2160); XCTAssertEqual(a.source, .remux); XCTAssertTrue(a.hdr); XCTAssertFalse(a.isCam)
        for n in ["Film 2026 1080p HDCAM x264", "Film.2026.1080p.HDTS", "Film (2026) 1080p TELESYNC", "Film 2026 HD-TS 1080p", "Film 2026 1080p CAMRip", "Film.2026.1080p.V2.CAM", "Film 2026 1080p DVDScr", "Film 2026 1080p TS", "Film 2026 1080p HDTC", "Film 2026 1080p WEB-DL HC", "Film 2026 1080p WEB CLEAN AUDIO CAM"] { XCTAssertTrue(r(n).isCam, n) }
        for n in ["Cam 2018 1080p WEB-DL", "Film 2026 1080p WEB-DL DDP5.1", "Film 2020 1080p BluRay DTS-HD MA"] { XCTAssertFalse(r(n).isCam, n) }
        XCTAssertEqual(r("The.Bear.S02.1080p").content, .seasons(2...2))
        XCTAssertEqual(r("The Bear Season 1-3 1080p").content, .seasons(1...3))
        XCTAssertEqual(r("The.Bear.S01-S03.1080p").content, .seasons(1...3))
        XCTAssertEqual(r("The.Bear.S02E05.1080p").content, .episodes(season: 2, 5...5))
        XCTAssertEqual(r("The.Bear.S02E01-E08.1080p").content, .episodes(season: 2, 1...8))
        XCTAssertEqual(r("Film.2020.1080p.WEB-DL.ITA.ENG").languages, ["ita", "eng"])
        XCTAssertEqual(r("Film.2020.1080p.WEB-DL.SUBITA").languages, [])
        XCTAssertTrue(r("Film.2020.2160p.WEB.AV1").isUnplayable)
        XCTAssertTrue(r("Film.2020.COMPLETE.UHD.BLURAY.2160p").isUnplayable)
    }
    func testYTSLinkBecomesMagnet() {
        let y = Release(name: "A B", link: "https://yts.pw/torrent/download/50B7DAFB7137CBECF045F78E8EFB50B7DAFB7137", size: 1, seeds: 1)
        XCTAssertTrue(y.downloadURL.hasPrefix("magnet:?xt=urn:btih:50b7dafb7137cbecf045f78e8efb50b7dafb7137&dn=A%20B&tr="))
    }
    func testTitleMatch() {
        let p = pick(film("Dune: Part Two", 2024))
        XCTAssertTrue(p.matches(r("Dune.Part.Two.2024.1080p"))); XCTAssertTrue(p.matches(r("[ www.x.org ] - Dune Part 2 (2024) 1080p")))
        XCTAssertFalse(p.matches(r("Dune.2021.1080p")))
        XCTAssertFalse(pick(film("Nosferatu", 2024)).matches(r("Nosferatu.1922.1080p.BluRay")))
        XCTAssertFalse(pick(film("Dune", 2021)).matches(r("Dune Part Two 2024 1080p")))
        XCTAssertTrue(pick(film("Blade Runner 2049", 2017)).matches(r("Blade.Runner.2049.2017.2160p")))
        XCTAssertTrue(pick(film("1917", 2019)).matches(r("1917.2019.1080p")))
        XCTAssertFalse(pick(serie("The Bear")).matches(r("The.Bear.and.the.Nightingale.S01.1080p")))
        XCTAssertFalse(pick(serie("The Office")).matches(r("The.Office.UK.S01.1080p")))
        var t = serie("Money Heist"); t.typed = "la casa de papel"
        XCTAssertTrue(pick(t).matches(r("La.Casa.de.Papel.S01.1080p")))
    }
    func testSpeedNeverBelow1080AndQualityPrefers4K() {
        let a = [r("Film 2020 720p BluRay", 1, 5000), r("Film 2020 1080p WEB-DL", 4, 900), r("Film 2020 2160p WEB-DL", 18, 300), r("Film 2020 2160p REMUX", 60, 12), r("Film 2020 2160p BluRay REMUX HDR", 70, 3)]
        XCTAssertEqual(names(pick(film("Film", 2020), .speed).pickMovie(a)), ["Film 2020 1080p WEB-DL"])
        XCTAssertEqual(names(pick(film("Film", 2020)).pickMovie(a)), ["Film 2020 2160p REMUX"])
        if case .fewSeeds = pick(film("Film", 2020), .speed).pickMovie([r("Film 2020 1080p WEB-DL", 4, 15)]) {} else { XCTFail() }
        if case .nothing = pick(film("Film", 2020), .speed).pickMovie([a[0]]) {} else { XCTFail() }
        XCTAssertEqual(names(Picker(title: film("Film", 2020), mode: .quality, language: nil, maxSize: 20_000_000_000).pickMovie(a)), ["Film 2020 2160p WEB-DL"])
    }
    func testBestFittingFollowsTheMode() {
        func fit(_ t: Title, _ w: Wanted, _ m: Mode, _ rs: [Release], _ gb: Double) -> [String]? {
            let f = Finder.Found(request: Request(title: t, wanted: w, mode: m, language: nil), releases: rs)
            guard case .found(let p) = f.outcome() else { return nil }
            return f.bestFitting(Int64(gb * 1e9), insteadOf: p)?.releases.map(\.name)
        }
        let a = [r("Film 2020 1080p WEBRip", 3, 300), r("Film 2020 1080p WEB-DL", 16, 2000), r("Film 2020 1080p BluRay", 9, 40), r("Film 2020 2160p WEB-DL", 12, 30), r("Film 2020 2160p REMUX", 60, 500)]
        XCTAssertEqual(fit(film("Film", 2020), .unspecified, .quality, a, 20), ["Film 2020 2160p WEB-DL"], "non il più veloce né il più pesante")
        XCTAssertEqual(fit(film("Film", 2020), .unspecified, .quality, a, 10), ["Film 2020 1080p BluRay"])
        XCTAssertEqual(fit(film("Film", 2020), .unspecified, .quality, a, 2), nil)
        // In Velocità il più veloce (9 GB) non ci sta: il successivo più veloce, non il più bello.
        let v = [r("Film 2020 1080p WEB-DL", 9, 500), r("Film 2020 1080p BluRay", 7.5, 30), r("Film 2020 1080p WEBRip", 5, 60)]
        XCTAssertEqual(fit(film("Film", 2020), .unspecified, .speed, v, 8), ["Film 2020 1080p WEBRip"])
        XCTAssertEqual(fit(film("Film", 2020), .unspecified, .quality, v + [r("Film 2020 2160p REMUX", 60)], 8), ["Film 2020 1080p BluRay"])
        // Conta la qualità reale, non l'etichetta; ma i GB che non si notano non servono.
        let big = r("Film 2020 2160p REMUX", 70, 500)
        func one(_ rs: [Release], _ gb: Double) -> [String]? { fit(film("Film", 2020), .unspecified, .quality, rs + [big], gb) }
        XCTAssertEqual(one([r("Film 2020 2160p BluRay x265", 4.5, 200), r("Film 2020 1080p BluRay x264", 11, 50)], 20), ["Film 2020 1080p BluRay x264"])
        XCTAssertEqual(one([r("Film 2020 2160p BRRip HDR x265", 9, 73), r("Film 2020 2160p WEB-DL HDR", 28, 1200)], 40), ["Film 2020 2160p WEB-DL HDR"])
        XCTAssertEqual(one([r("Film 2020 2160p WEB-DL", 24, 100), r("Film 2020 2160p WEB-DL x265", 39, 100)], 40), ["Film 2020 2160p WEB-DL"])
        // Gli episodi in 4K non ci stanno, il pacchetto sì: pesa più della quota media per episodio.
        let t = serie("The Bear"), uhd = (1...3).map { r("The.Bear.S02E0\($0).2160p.WEB-DL", 10, 80) }, low = (1...3).map { r("The.Bear.S02E0\($0).1080p.WEBRip", 1, 80) }
        let pack = r("The.Bear.S02.1080p.BluRay", 14, 50)
        XCTAssertEqual(fit(t, .seasons([2]), .quality, uhd + low + [pack], 20), [pack.name])
        XCTAssertEqual(fit(t, .seasons([2]), .quality, uhd + low + [pack], 8), low.map(\.name))
        let fast = r("The.Bear.S02.1080p.WEB-DL", 20, 900)
        XCTAssertEqual(fit(t, .seasons([2]), .speed, uhd + [fast, pack], 18), [pack.name])
        XCTAssertEqual(fit(t, .seasons([2]), .quality, uhd + low.dropLast(), 20), nil, "mai una versione incompleta")
    }
    func testQualityLooksBeyondTheLabel() {
        let f = film("Film", 2020), small4K = r("Film 2020 2160p BluRay x265", 4.5, 200), good = r("Film 2020 1080p BluRay x264", 11, 50)
        XCTAssertEqual(names(pick(f).pickMovie([small4K, good])), [good.name])
        XCTAssertEqual(names(pick(f).pickMovie([small4K, good, r("Film 2020 2160p WEB-DL", 20, 12)])), ["Film 2020 2160p WEB-DL"])
        // Gli episodi singoli battono il pacchetto solo se la differenza si nota.
        let t = serie("The Bear"), pack = r("The.Bear.S02.2160p.WEB-DL", 15, 60)
        func eps(_ q: String, _ gb: Double) -> [Release] { (1...3).map { r("The.Bear.S02E0\($0).\(q)", gb, 80) } }
        XCTAssertEqual(names(pick(t).pickSeason([pack] + eps("2160p.WEB-DL", 5.5), 2)), [pack.name])
        XCTAssertEqual(names(pick(t).pickSeason([pack] + eps("2160p.WEBRip", 1), 2)), [pack.name])
    }
    func testBestFittingIsFast() {
        let t = serie("The Bear", Dictionary(uniqueKeysWithValues: (1...8).map { ($0, Array(1...10)) }))
        var rs: [Release] = []
        for s in 1...8 { for i in 0..<6 { rs.append(r("The.Bear.S0\(s).\(i % 2 == 0 ? 1080 : 2160)p.WEB-DL.G\(i)", 15 + Double(s * 7 + i), 60)) }
            for e in 1...10 { for i in 0..<5 { rs.append(r("The.Bear.S0\(s)E\(e < 10 ? "0" : "")\(e).\(i % 2 == 0 ? 1080 : 2160)p.WEB-DL.G\(i)", 2 + Double(s * 50 + e * 5 + i) / 100, 60)) } } }
        let f = Finder.Found(request: Request(title: t, wanted: .allSeasons, mode: .quality, language: nil), releases: rs), t0 = Date()
        XCTAssertNotNil(f.bestFitting(450_000_000_000, insteadOf: Plan([])))
        print("bestFitting: \(rs.count) release in \(Date().timeIntervalSince(t0)) s")
    }
    func testCamAndFakes() {
        let t = film("Film", 2026, daysAgo: 10)
        func cam(_ a: [Release]) -> Bool { if case .onlyCam = pick(t).pickMovie(a) { return true }; return false }
        XCTAssertTrue(cam([r("Film 2026 1080p HDCAM")]))
        XCTAssertTrue(cam([r("Film 2026 1080p HDTS"), r("Film 2026 1080p WEB-DL", 4, 900)]))
        XCTAssertFalse(cam([r("Film 2026 1080p HDTS"), r("Film 2026 1080p WEB-DL"), r("Film 2026 2160p WEB-DL", 20)]))
        if case .nothing = pick(t).pickMovie([r("Film 2026 1080p x264")]) {} else { XCTFail("senza fonte dichiarata non è affidabile") }
        if case .nothing = pick(film("Film", 2020)).pickMovie([r("Film 2020 2160p WEB-DL", 0.7)]) {} else { XCTFail("troppo piccolo") }
    }
    func testOvercompressed1080pIsRejected() {
        let t = serie("The Bear")
        XCTAssertEqual(names(pick(t, .speed).pickEpisodes([r("The.Bear.S02E01.1080p.HEVC-MeGusta", 0.234, 900), r("The.Bear.S02E01.1080p.WEB-DL", 1.4, 60)], season: 2, [1])), ["The.Bear.S02E01.1080p.WEB-DL"])
    }
    func testIpcMessage() {
        let m = QBittorrent.message(["magnet:?a", "https://x/a|b"], savePath: "/Video e Audio")
        let body = "@savePath=/Video e Audio|@skipDialog=1|magnet:?a|https://x/a%7Cb"
        XCTAssertEqual(Array(m.prefix(4)), [0, 0, 0, UInt8(body.utf8.count)]); XCTAssertEqual(String(decoding: m.dropFirst(4), as: UTF8.self), body)
    }
    func testWindowState() {
        let ini = "[GUI]\nLog=false\nStartUpWindowState=Normal\n\n[Meta]\nA=@ByteArray(\\0\\x1)\n"
        let m = QBittorrent.settingWindowState(ini, "Minimized")
        XCTAssertEqual(m.old, "Normal"); XCTAssertEqual(m.text, ini.replacingOccurrences(of: "Normal", with: "Minimized"))
        XCTAssertEqual(QBittorrent.settingWindowState(m.text, m.old).text, ini)
        for i in ["[GUI]\nLog=false\n", "[Meta]\nA=1\n"] {
            let x = QBittorrent.settingWindowState(i, "Minimized")
            XCTAssertNil(x.old); XCTAssertTrue(x.text.contains("[GUI]\nStartUpWindowState=Minimized\n"))
        }
        XCTAssertEqual(QBittorrent.settingWindowState(QBittorrent.settingWindowState("[GUI]\nLog=false\n", "Minimized").text, nil).text, "[GUI]\nLog=false\n")
    }
    func testLanguage() {
        let a = [r("Film 2020 2160p BluRay ITA", 30, 500), r("Film 2020 1080p BluRay", 9), r("Film 2020 1080p WEB-DL ITA ENG", 9)]
        XCTAssertEqual(names(pick(film("Film", 2020)).pickMovie(a)), ["Film 2020 1080p BluRay"])
        XCTAssertEqual(names(pick(film("Film", 2020), .quality, "ita").pickMovie(a)), ["Film 2020 2160p BluRay ITA"])
        XCTAssertEqual(names(pick(film("Film", 2020, country: "Italy")).pickMovie([a[0]])), ["Film 2020 2160p BluRay ITA"])
        if case .nothing = pick(film("Film", 2020, country: "Japan")).pickMovie([r("Film 2020 1080p BluRay ENGLISH DUBBED")]) {} else { XCTFail() }
    }
    func testSeasons() {
        let t = serie("The Bear")
        let pack = r("The.Bear.S02.1080p.WEB-DL", 9, 300), uhd = (1...3).map { r("The.Bear.S02E0\($0).2160p.WEB-DL", 5, 80) }
        XCTAssertEqual(names(pick(t).pickSeason([pack] + uhd, 2)), uhd.map(\.name))
        XCTAssertEqual(names(pick(t).pickSeason([pack] + uhd.dropLast(), 2)), [pack.name], "episodi incompleti non battono il pacchetto")
        XCTAssertEqual(names(pick(t, .speed).pickSeason([pack] + uhd, 2)), [pack.name])
        XCTAssertEqual(names(pick(t).pickEpisodes([pack] + uhd, season: 2, [2])), [uhd[1].name])
        let all = r("The.Bear.S01-S02.1080p.WEB-DL", 16, 200), s1 = r("The.Bear.S01.1080p.WEB-DL", 7, 40)
        XCTAssertEqual(names(pick(t).pickSeasons([all, pack, s1], [1, 2])), [all.name])
        XCTAssertEqual(names(pick(t).pickSeasons([pack, s1], [1, 2])), [s1.name, pack.name])
        XCTAssertEqual(names(pick(t).pickSeasons([all, pack], [2])), [pack.name], "mai più stagioni di quelle chieste")
        if case .found(let p) = pick(t).pickSeason(Array(uhd.dropLast()), 2) { XCTAssertEqual(p.notes, ["Episodi non trovati: 3"]) } else { XCTFail() }
    }
    func testPython() {
        func find(_ c: String?, _ there: Set<String>, tools: Bool = false) -> String? { Python.find(configured: c, exists: there.contains, appleTools: { tools }) }
        XCTAssertEqual(find("/a/python3", ["/a/python3", "/opt/homebrew/bin/python3"]), "/a/python3")
        XCTAssertEqual(find("/tolto/python3", ["/opt/homebrew/bin/python3"]), "/opt/homebrew/bin/python3")
        XCTAssertNil(find(nil, ["/usr/bin/python3"]), "senza strumenti Apple è un segnaposto")
        XCTAssertEqual(find(nil, ["/usr/bin/python3"], tools: true), "/usr/bin/python3")
    }
    func testUnquote() {
        XCTAssertEqual(Paths.unquote("/Video e Audio"), "/Video e Audio"); XCTAssertNil(Paths.unquote(""))
        XCTAssertEqual(Paths.unquote(#""/Film, serie e \"altro\"""#), #"/Film, serie e "altro""#)
    }
    func testEngineOutput() {
        let x = Engines.parse("magnet:?xt=urn:btih:EA7DCDFD19AE0BE46E3BF52EF310225F7AA97855|A 1080p|100|91|7|https://s|d|1\nConnection error: x\nhttp://127.0.0.1:9117|Jackett: api key error!|-1|-1|-1|u|d|-1\n")
        XCTAssertEqual(x.count, 1); XCTAssertEqual(x[0].seeds, 91)
    }
}
