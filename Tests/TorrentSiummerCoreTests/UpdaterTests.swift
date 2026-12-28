import XCTest
@testable import TorrentSiummerCore

final class UpdaterTests: XCTestCase {
    func testVersions() {
        for (a, b) in [("1.5.0", "1.4.1"), ("1.10.0", "1.9.9"), ("2.0", "1.9.9"), ("1.4.0.1", "1.4")] { XCTAssertTrue(Updater.isNewer(a, than: b), a); XCTAssertFalse(Updater.isNewer(b, than: a), b) }
        for (a, b) in [("1.4", "1.4.0"), ("1.5.0", "1.5.0"), ("2.0-beta", "1.0.0"), ("", "1.0.0"), ("1..2", "1.0.0")] { XCTAssertFalse(Updater.isNewer(a, than: b), a) }
    }
    func testParse() {
        func json(_ asset: String) -> Data { Data(#"{"tag_name":"v1.5.0","assets":[{"name":"\#(asset)","browser_download_url":"https://example.com/a.zip","digest":"sha256:ab"}]}"#.utf8) }
        XCTAssertEqual(Updater.parse(json("TorrentSiummer.zip"), current: "1.4.1"), .init(version: "1.5.0", zip: URL(string: "https://example.com/a.zip")!, sha256: "ab"))
        XCTAssertNil(Updater.parse(json("TorrentSiummer.zip"), current: "1.5.0"))
        XCTAssertNil(Updater.parse(json("altro.zip"), current: "1.4.1"))   // release senza app: non si propone
        XCTAssertNil(Updater.parse(Data("no".utf8), current: "1.4.1"))
    }

    /// Scambio vero su cartelle temporanee: riesce con lo zip giusto, altrimenti la vecchia app resta intatta.
    func testSwap() throws {
        let fm = FileManager.default, dir = fm.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? fm.removeItem(at: dir) }
        func bundle(_ at: URL, _ v: String) throws {
            try fm.createDirectory(at: at.appending(path: "Contents/MacOS"), withIntermediateDirectories: true)
            try fm.copyItem(atPath: "/usr/bin/true", toPath: at.appending(path: "Contents/MacOS/TorrentSiummer").path)
            let info: NSDictionary = ["CFBundleIdentifier": Updater.bundleID, "CFBundleExecutable": "TorrentSiummer", "CFBundlePackageType": "APPL", "CFBundleShortVersionString": v]
            try info.write(to: at.appending(path: "Contents/Info.plist"))
            XCTAssertEqual(try QBittorrent.sh("/usr/bin/codesign", ["--force", "--sign", "-", at.path]), 0)
        }
        let app = dir.appending(path: "Applicazioni/TorrentSiummer.app"), new = dir.appending(path: "build/TorrentSiummer.app"), zip = dir.appending(path: "a.zip")
        try bundle(app, "1.0.0"); try bundle(new, "2.0.0")
        XCTAssertEqual(try QBittorrent.sh("/usr/bin/ditto", ["-c", "-k", "--keepParent", new.path, zip.path]), 0)
        func version() -> String? { NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))?["CFBundleShortVersionString"] as? String }
        func run(_ v: String, _ sha: String?) throws { try Updater.swap(zip: zip, .init(version: v, zip: zip, sha256: sha), app: app, work: dir.appending(path: "w-" + UUID().uuidString).creating()) }
        XCTAssertThrowsError(try run("2.0.0", "00")); XCTAssertEqual(version(), "1.0.0")   // impronta sbagliata
        XCTAssertThrowsError(try run("3.0.0", nil)); XCTAssertEqual(version(), "1.0.0")    // versione diversa da quella annunciata
        try run("2.0.0", nil); XCTAssertEqual(version(), "2.0.0")
    }
}
private extension URL { func creating() throws -> URL { try FileManager.default.createDirectory(at: self, withIntermediateDirectories: true); return self } }
