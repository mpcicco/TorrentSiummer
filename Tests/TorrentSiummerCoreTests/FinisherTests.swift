import CryptoKit
import XCTest
@testable import TorrentSiummerCore

final class FinisherTests: XCTestCase {
    private func t(_ state: String, _ hash: String = "a", done: Double? = 100) -> WebAPI.Torrent {
        .init(hash: hash, name: hash, content_path: "/x", state: state, magnet_uri: nil, added_on: nil, infohash_v1: nil, save_path: nil, completion_on: done)
    }

    func testRules() {
        let now = Date(timeIntervalSince1970: 1000)
        func over(_ x: WebAPI.Torrent, held: Set<String> = []) -> Bool { !Finisher.finished([x], held: held, now: now).isEmpty }
        for s in ["uploading", "stalledUP", "queuedUP", "forcedUP", "stoppedUP", "pausedUP"] { XCTAssertTrue(over(t(s)), s) }
        for s in ["downloading", "metaDL", "stalledDL", "stoppedDL", "checkingUP", "moving", "missingFiles", "error", "unknown"] { XCTAssertFalse(over(t(s)), s) }
        XCTAssertFalse(over(t("uploading", done: 995)), "appena finito")
        XCTAssertFalse(over(t("uploading"), held: ["a"]), "da controllare")
        XCTAssertTrue(Finisher.nothingLeft([])); XCTAssertTrue(Finisher.nothingLeft([t("stoppedDL"), t("pausedDL")]))
        for s in ["downloading", "metaDL", "stalledDL", "queuedDL", "checkingDL", "moving", "error", "missingFiles", "uploading"] { XCTAssertFalse(Finisher.nothingLeft([t("stoppedDL"), t(s)]), s) }
    }

    /// Con un qBittorrent vero, in un profilo di prova: SIUMMER_QBT_PROFILE=/tmp/xyz swift test --filter FinisherTests/testLive
    @MainActor func testLive() async throws {
        guard let profile = QBittorrent.testProfile else { throw XCTSkip("serve SIUMMER_QBT_PROFILE") }
        let fm = FileManager.default, root = QBittorrent.saveFolder, config = QBittorrent.configFile
        let dir = fm.temporaryDirectory.appending(path: "siummer-" + UUID().uuidString), accessFile = dir.appending(path: "accesso.json")
        for u in [root, dir, config.deletingLastPathComponent()] { try fm.createDirectory(at: u, withIntermediateDirectories: true) }
        defer { try? fm.removeItem(at: dir) }
        try "[LegalNotice]\nAccepted=true\n".write(to: config, atomically: true, encoding: .utf8)
        WebAPI.prepare(enabled: true, config: config, accessFile: accessFile)

        /// Con `complete` i file ci sono già e risulta finito; altrimenti resta in attesa di qualcuno che lo condivida.
        func torrent(_ n: String, complete: Bool) throws -> String {
            let data = Data((n + String(repeating: "x", count: 2000)).utf8)
            if complete { try data.write(to: root.appending(path: n)) }
            let b = Data("d4:infod6:lengthi\(data.count)e4:name\(n.utf8.count):\(n)12:piece lengthi16384e6:pieces20:".utf8) + Data(Insecure.SHA1.hash(data: data)) + Data("ee".utf8)
            let f = dir.appending(path: n + ".torrent"); try b.write(to: f); return f.path
        }
        let launched = Date()
        try await QBittorrent.launchHidden(try XCTUnwrap(QBittorrent.app))
        defer { _ = try? QBittorrent.sh("/usr/bin/pkill", ["-f", "profile=\(profile)"]) }
        let api = try XCTUnwrap(WebAPI(config: config, accessFile: accessFile))
        func until(_ s: Double, _ ok: () async -> Bool) async -> Bool { for _ in 0..<Int(s * 4) { if await ok() { return true }; try? await Task.sleep(for: .milliseconds(250)) }; return false }
        func names() async -> [String] { ((try? await api.torrents()) ?? []).map(\.name).sorted() }
        func send(_ p: String, _ n: Int) async { XCTAssertTrue(QBittorrent.send(QBittorrent.message([p], savePath: root.path))); let ok = await until(10) { await names().count == n }; XCTAssertTrue(ok) }
        let up = await until(25) { await api.works() }; XCTAssertTrue(up, "qBittorrent non risponde")
        let f = Finisher(check: FileCheck(data: dir) { api }) { api }

        // Aperto a mano, elenco vuoto: resta aperto.
        for _ in 0..<3 { let c = await f.run(launched: launched); XCTAssertFalse(c) }
        await send(try torrent("finito.mkv", complete: true), 1)
        await send(try torrent("in corso.mkv", complete: false), 2)
        let removed = await until(30) { _ = await f.run(launched: launched); return await names() == ["in corso.mkv"] }; XCTAssertTrue(removed)
        XCTAssertTrue(fm.fileExists(atPath: root.path + "/finito.mkv"), "il file deve restare")
        // Uno è ancora in corso: non si chiude. Messo in pausa, sì.
        for _ in 0..<3 { let c = await f.run(launched: launched); XCTAssertFalse(c) }
        XCTAssertTrue(QBittorrent.isRunning())
        let left = try await api.torrents(); _ = try await api.call("torrents/stop", ["hashes": left[0].hash])
        let closed = await until(30) { await f.run(launched: launched) }; XCTAssertTrue(closed)
        XCTAssertFalse(QBittorrent.isRunning()); XCTAssertTrue(fm.fileExists(atPath: root.path + "/finito.mkv"))
    }
}
