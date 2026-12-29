import CryptoKit
import XCTest
@testable import TorrentSiummerCore

final class FileCheckTests: XCTestCase {
    static let series = Title(id: "x", name: "Serie", isSeries: true, year: 2020)
    func judge(_ f: [(String, Int64)]) -> FileCheck.Verdict { FileCheck.judge(f.enumerated().map { .init(index: $0.offset, name: $0.element.0, size: $0.element.1) }) }

    func testJudge() {
        XCTAssertEqual(judge([("Film/Film.mkv", 9000), ("Film/Film.ita.srt", 1), ("Film/info.nfo", 1)]), .ok(skip: []))
        XCTAssertEqual(judge([("Film/Film.MKV", 9000), ("Film/Codec.exe", 5), ("Film/www.sito.url", 1)]), .ok(skip: [1, 2]))
        XCTAssertEqual(judge([("Serie.S01E01.1080p.zip", 30)]), .fake([".zip"]))
        XCTAssertEqual(judge([("Serie.S01E01.mkv.lnk", 30), ("leggimi.txt", 1)]), .fake([".lnk"]))
        XCTAssertEqual(judge([("F/film.rar", 9000), ("F/sample.mkv", 50)]), .fake([".rar"]))
        XCTAssertEqual(judge([("F/film.mkv ", 9)]), .ok(skip: []))
        XCTAssertEqual(judge([("F/film.mkv.exe ", 9)]), .fake([".exe"]))
        XCTAssertEqual(judge([("Cartella.mkv/senza estensione", 9)]), .fake([]))
    }

    func testNames() {
        func bad(_ n: String) -> Bool { Release(name: n, link: "", size: 1, seeds: 1).isUnplayable }
        for n in ["Serie S01E01 1080p WEB.7z", "Film 2020 1080p.pif", "Film.2020.1080p.mkv.zip"] { XCTAssertTrue(bad(n), n) }
        for n in ["Film 2020 1080p BluRay x264-www.sito.com - GRP", "The.App.2019.1080p.WEB-DL.mkv"] { XCTAssertFalse(bad(n), n) }
    }

    func testNarrowed() {
        let r = Request(title: Self.series, wanted: .seasons([1]), mode: .quality, language: nil)
        XCTAssertEqual(FileCheck.narrowed(r, Release(name: "Serie S01E03 1080p", link: "", size: 1, seeds: 1)).wanted, .episodes(season: 1, [3]))
        XCTAssertEqual(FileCheck.narrowed(r, Release(name: "Serie S01 1080p", link: "", size: 1, seeds: 1)).wanted, .seasons([1]))
    }

    /// Con un qBittorrent vero, in un profilo di prova: SIUMMER_QBT_PROFILE=/tmp/xyz swift test --filter FileCheckTests/testLive
    @MainActor func testLive() async throws {
        guard let profile = QBittorrent.testProfile else { throw XCTSkip("serve SIUMMER_QBT_PROFILE") }
        let fm = FileManager.default, root = QBittorrent.saveFolder, config = QBittorrent.configFile
        let dir = fm.temporaryDirectory.appending(path: "siummer-" + UUID().uuidString), accessFile = dir.appending(path: "accesso.json")
        for u in [root, dir, config.deletingLastPathComponent()] { try fm.createDirectory(at: u, withIntermediateDirectories: true) }
        defer { try? fm.removeItem(at: dir) }
        try "[LegalNotice]\nAccepted=true\n".write(to: config, atomically: true, encoding: .utf8)
        WebAPI.prepare(enabled: true, config: config, accessFile: accessFile)

        /// Crea torrent e file già scaricati. Restituisce percorso del .torrent e hash.
        func torrent(_ n: String, _ files: [(String, Int)]) throws -> (path: String, hash: String) {
            func s(_ x: String) -> Data { Data("\(x.utf8.count):\(x)".utf8) }
            var all = Data(), list = Data()
            for (f, size) in files {
                let d = Data((n + f + String(repeating: "x", count: size)).utf8); all += d
                try fm.createDirectory(at: root.appending(path: n), withIntermediateDirectories: true)
                try d.write(to: root.appending(path: n).appending(path: f))
                list += Data("d6:lengthi\(d.count)e4:pathl".utf8) + s(f) + Data("ee".utf8)
            }
            let info = Data("d5:filesl".utf8) + list + Data("e".utf8) + s("name") + s(n) + Data("12:piece lengthi16384e6:pieces20:".utf8) + Data(Insecure.SHA1.hash(data: all)) + Data("e".utf8)
            let f = dir.appending(path: n + ".torrent"); try (Data("d4:info".utf8) + info + Data("e".utf8)).write(to: f)
            return (f.path, Insecure.SHA1.hash(data: info).map { String(format: "%02x", $0) }.joined())
        }
        let mine = try torrent("Gioco", [("setup.exe", 3000)])
        let good = try torrent("Buono", [("film.mkv", 5000), ("film.srt", 10), ("codec.exe", 100)])
        let bad = try torrent("Falso", [("film.mkv.exe", 3000)])
        let late = try torrent("Senza hash", [("film.zip", 3000)])

        try await QBittorrent.launchHidden(try XCTUnwrap(QBittorrent.app))
        defer { _ = try? QBittorrent.sh("/usr/bin/pkill", ["-f", "profile=\(profile)"]) }
        let api = try XCTUnwrap(WebAPI(config: config, accessFile: accessFile))
        func until(_ s: Double, _ ok: () async -> Bool) async -> Bool { for _ in 0..<Int(s * 4) { if await ok() { return true }; try? await Task.sleep(for: .milliseconds(250)) }; return false }
        func names() async -> [String] { ((try? await api.torrents()) ?? []).map(\.name).sorted() }
        let up = await until(25) { await api.works() }; XCTAssertTrue(up, "qBittorrent non risponde")
        func send(_ paths: [String], _ n: Int) async { XCTAssertTrue(QBittorrent.send(QBittorrent.message(paths, savePath: root.path))); let ok = await until(10) { await names().count == n }; XCTAssertTrue(ok) }

        // Un gioco aggiunto a mano prima: non va mai toccato, nemmeno se TorrentSiummer lo "riaggiunge".
        await send([mine.path], 1); try await Task.sleep(for: .seconds(4))
        let check = FileCheck(data: dir) { api }, request = Request(title: Self.series, wanted: .unspecified, mode: .quality, language: nil)
        func release(_ n: String, _ link: String) -> Release { Release(name: n, link: link, size: 1, seeds: 1) }
        var from = Date()
        await send([good.path, bad.path], 3)
        await check.expect([release("Gioco", "magnet:?xt=urn:btih:" + mine.hash), release("Buono", "magnet:?xt=urn:btih:" + good.hash), release("Falso", "magnet:?xt=urn:btih:" + bad.hash)], request, from: from)
        var fakes: [FileCheck.Fake] = []
        let first = await until(10) { fakes += await check.check(); return !fakes.isEmpty }; XCTAssertTrue(first)
        XCTAssertEqual(fakes.map(\.name), ["Falso"]); XCTAssertEqual(fakes.first?.kinds, [".exe"])
        let left = await until(5) { await names() == ["Buono", "Gioco"] }; XCTAssertTrue(left)
        let gone = await until(5) { !fm.fileExists(atPath: root.path + "/Falso/film.mkv.exe") }; XCTAssertTrue(gone)
        struct Prio: Decodable { var name: String, priority: Int }
        let prio = try JSONDecoder().decode([Prio].self, from: await api.call("torrents/files?hash=" + good.hash))
        XCTAssertEqual(prio.filter { $0.priority == 0 }.map(\.name), ["Buono/codec.exe"])

        try await Task.sleep(for: .seconds(3)); from = Date(); fakes = []
        await send([late.path], 3)
        await check.expect([release("Senza hash", "https://sito.example/1.torrent")], request, from: from)
        let second = await until(10) { fakes += await check.check(); return !fakes.isEmpty }; XCTAssertTrue(second)
        XCTAssertEqual(fakes.map(\.name), ["Senza hash"])
        let end = await until(5) { await names() == ["Buono", "Gioco"] }; XCTAssertTrue(end)
        XCTAssertTrue(fm.fileExists(atPath: root.path + "/Gioco/setup.exe"))
        let known = await FileCheck(data: dir) { api }.fakes; XCTAssertEqual(known, [bad.hash, "https://sito.example/1.torrent"])
    }
}
