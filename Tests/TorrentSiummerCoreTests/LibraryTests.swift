import CryptoKit
import XCTest
@testable import TorrentSiummerCore

final class LibraryTests: XCTestCase {
    let fm = FileManager.default
    var dir: URL!
    override func setUpWithError() throws { dir = fm.temporaryDirectory.appending(path: "siummer-" + UUID().uuidString).resolvingSymlinksInPath(); try fm.createDirectory(at: dir, withIntermediateDirectories: true) }
    override func tearDown() { try? fm.removeItem(at: dir) }

    func testConfig() {
        let a = WebAPI.Access(port: 50000, password: "x")
        let ini = "[GUI]\nA=1\n\n[Preferences]\nGeneral\\Locale=en\n"
        let on = WebAPI.enabling(ini, a, hash: "s:h")!
        XCTAssertTrue(on.contains("[Preferences]\nWebUI\\Enabled=true\nWebUI\\Address=127.0.0.1\nWebUI\\Port=50000\nWebUI\\Username=torrentsiummer\nWebUI\\Password_PBKDF2=\"@ByteArray(s:h)\"\nGeneral\\Locale=en"))
        XCTAssertNil(WebAPI.enabling(on, a, hash: "s:h"))
        XCTAssertEqual(WebAPI.disabling(on), ini)
        let theirs = "[Preferences]\nWebUI\\Enabled=true\nWebUI\\Username=admin\n"   // la usa già l'utente: non si tocca
        XCTAssertNil(WebAPI.enabling(theirs, a, hash: "")); XCTAssertNil(WebAPI.disabling(theirs))
        XCTAssertTrue(WebAPI.enabling("[GUI]\n", a, hash: "")!.hasPrefix("[Preferences]\nWebUI"))
    }
    func testPasswordHash() {   // valore calcolato con hashlib di Python
        XCTAssertEqual(WebAPI.passwordHash("prova", salt: Array(0..<16)), "AAECAwQFBgcICQoLDA0ODw==:hzru2Z2AYXPaNA63/rpOHNFdN7XWWWaW4r9YQ13G25i/GLhrrbR4sNp1GNI3OOr3L1h8O6YM4Lu835olU/vUig==")
    }

    func testFate() async throws {
        let root = dir.appending(path: "Film"), out = dir.appending(path: "Altrove")
        for u in [root, out] { try fm.createDirectory(at: u, withIntermediateDirectories: true) }
        let lib = Library(root: root, data: dir, grace: 0) { nil }, vol = try XCTUnwrap(Library.volume(of: root))
        func seen(_ n: String) throws -> Library.Seen {
            let u = root.appending(path: n); try fm.createDirectory(at: u, withIntermediateDirectories: true); try Data("x".utf8).write(to: u.appending(path: "f.mkv"))
            return .init(name: n, path: u.path, bookmark: try u.bookmarkData(), volume: vol)
        }
        func check(_ s: Library.Seen, _ f: Library.Fate, _ m: String, line: UInt = #line) async { let r = await lib.fate(s, vol); XCTAssertEqual(r, f, m, line: line) }
        let a = try seen("presente"); await check(a, .present, "presente")
        let b = try seen("eliminato"); try fm.removeItem(atPath: b.path); await check(b, .deleted, "eliminato")
        let c = try seen("rinominato"); try fm.moveItem(atPath: c.path, toPath: root.path + "/nuovo nome"); await check(c, .moved, "rinominato")
        let d = try seen("spostato"); try fm.moveItem(atPath: d.path, toPath: out.path + "/spostato"); await check(d, .moved, "spostato")
        let t = try seen("cestinato"); try fm.createDirectory(atPath: dir.path + "/.Trash", withIntermediateDirectories: true)
        try fm.moveItem(atPath: t.path, toPath: dir.path + "/.Trash/cestinato"); await check(t, .deleted, "cestinato")
        var e = b; e.volume = "altro disco"; await check(e, .unknown, "disco diverso")
        XCTAssertNil(Library.volume(of: dir.appending(path: "scollegato")))
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: a.path); XCTAssertFalse(Library.missing(a.path + "/f.mkv")); try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: a.path)
    }

    /// Con un qBittorrent vero, ma con profilo, porta e cartelle di prova: SIUMMER_QBT_PROFILE=/tmp/xyz swift test --filter testLive
    @MainActor func testLive() async throws {
        guard let profile = QBittorrent.testProfile else { throw XCTSkip("serve SIUMMER_QBT_PROFILE") }
        let root = QBittorrent.saveFolder, out = dir.appending(path: "Altrove"), accessFile = dir.appending(path: "accesso.json"), config = QBittorrent.configFile
        for u in [root, out, config.deletingLastPathComponent()] { try fm.createDirectory(at: u, withIntermediateDirectories: true) }
        try "[LegalNotice]\nAccepted=true\n".write(to: config, atomically: true, encoding: .utf8)
        WebAPI.prepare(enabled: true, config: config, accessFile: accessFile)
        XCTAssertEqual(try fm.attributesOfItem(atPath: accessFile.path)[.posixPermissions] as? Int, 0o600)
        func torrent(_ n: String, folder: Bool) throws -> String {
            let data = Data((n + String(repeating: "x", count: 2000)).utf8), sha = Data(Insecure.SHA1.hash(data: data))
            let u = root.appending(path: n)
            if folder { try fm.createDirectory(at: u, withIntermediateDirectories: true) }
            try data.write(to: folder ? u.appending(path: "f.mkv") : u)
            func s(_ x: String) -> Data { Data("\(x.utf8.count):\(x)".utf8) }
            var b = Data("d4:infod".utf8)
            if folder { b += Data("5:filesld6:lengthi\(data.count)e4:pathl5:f.mkveee".utf8) } else { b += Data("6:lengthi\(data.count)e".utf8) }
            b += s("name") + s(n) + Data("12:piece lengthi16384e6:pieces20:".utf8) + sha + Data("ee".utf8)
            let f = dir.appending(path: n + ".torrent"); try b.write(to: f); return f.path
        }
        /// Una raccolta con una cartella per stagione.
        func pack(_ n: String, _ seasons: Int) throws -> String {
            let one = Data(String(repeating: "x", count: 2000).utf8)
            var b = Data("d4:infod5:filesl".utf8), all = Data()
            for i in 1...seasons {
                let u = root.appending(path: "\(n)/Season \(i)/\(n).S0\(i)E01.mkv"), name = u.lastPathComponent
                try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try one.write(to: u); all += one
                b += Data("d6:lengthi2000e4:pathl8:Season \(i)\(name.utf8.count):\(name)ee".utf8)
            }
            b += Data("e4:name\(n.utf8.count):\(n)12:piece lengthi16384e6:pieces20:".utf8) + Data(Insecure.SHA1.hash(data: all)) + Data("ee".utf8)
            let f = dir.appending(path: n + ".torrent"); try b.write(to: f); return f.path
        }
        let names = [("cartella", true), ("file.mkv", false), ("rinominato", true), ("spostato", true), ("resta è qui", true)]
        let files = try names.map { try torrent($0.0, folder: $0.1) } + [pack("Dark", 2), pack("Lost", 2)]
        try await QBittorrent.launchHidden(try XCTUnwrap(QBittorrent.app))
        defer { _ = try? QBittorrent.sh("/usr/bin/pkill", ["-f", "profile=\(profile)"]) }
        let api = try XCTUnwrap(WebAPI(config: config, accessFile: accessFile))
        func until(_ s: Double, _ ok: () async -> Bool) async -> Bool { for _ in 0..<Int(s * 4) { if await ok() { return true }; try? await Task.sleep(for: .milliseconds(250)) }; return false }
        func list() async -> [String] { ((try? await api.torrents()) ?? []).map(\.name).sorted() }
        let up = await until(25) { await api.works() }; XCTAssertTrue(up, "qBittorrent non risponde")
        XCTAssertTrue(QBittorrent.send(QBittorrent.message(files, savePath: root.path)))
        let added = await until(10) { await list().count == names.count + 2 }; XCTAssertTrue(added)
        let ready = await until(10) { ((try? await api.torrents()) ?? []).allSatisfy { !$0.state.hasPrefix("checking") } }; XCTAssertTrue(ready)

        let lib = Library(root: root, data: dir, grace: 1, trash: { try FileManager.default.removeItem(at: $0) }) { api }
        // Eliminati dall'elenco: una stagione su due di "Dark", tutta "Lost". Spariscono subito, senza aspettare la sorveglianza.
        let shelf = await lib.contents() ?? [], chosen = shelf.filter { $0.title == "Lost" || $0.title == "Dark" && $0.season == 1...1 }
        XCTAssertEqual(chosen.count, 3); let r = await lib.delete(chosen); XCTAssertEqual(r.problems, []); XCTAssertEqual(r.entries.count, 3)
        let gone = await until(3) { let l = await list(); return !l.contains("Lost") && l.contains("Dark") }; XCTAssertTrue(gone)
        let after = try await api.torrents(), dark = try XCTUnwrap(after.first { $0.name == "Dark" }), prio = try JSONSerialization.jsonObject(with: await api.call("torrents/files?hash=\(dark.hash)")) as? [[String: Any]]
        XCTAssertEqual(prio?.map { $0["priority"] as? Int == 0 }, [true, false])
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: root.path + "/Dark"), ["Season 2"])
        await lib.start(); let first = await lib.scan(); XCTAssertTrue(first)
        try? await Task.sleep(for: .seconds(1))
        try fm.removeItem(at: root.appending(path: "cartella")); try fm.removeItem(at: root.appending(path: "file.mkv"))
        try fm.moveItem(at: root.appending(path: "rinominato"), to: root.appending(path: "altro nome")); try fm.moveItem(at: root.appending(path: "spostato"), to: out.appending(path: "spostato"))
        let left = ["Dark", "resta è qui", "rinominato", "spostato"]
        let done = await until(15) { await list() == left }; let now = await list(); XCTAssertTrue(done, "\(now)")
        // Cartella intera irraggiungibile (come un disco scollegato): non si tocca nulla.
        try fm.moveItem(at: root, to: dir.appending(path: "via")); try? await Task.sleep(for: .seconds(8))
        let still = await list(); XCTAssertEqual(still, left)
        await lib.stop()
        XCTAssertTrue(fm.fileExists(atPath: out.path + "/spostato/f.mkv"))
        XCTAssertTrue(try String(contentsOf: dir.appending(path: "rimossi.json"), encoding: .utf8).contains("cartella"))
    }
}
