import XCTest
@testable import TorrentSiummerCore

final class ShelfTests: XCTestCase {
    let fm = FileManager.default
    var dir: URL!, root: URL!
    override func setUpWithError() throws {
        dir = fm.temporaryDirectory.appending(path: "siummer-" + UUID().uuidString).resolvingSymlinksInPath(); root = dir.appending(path: "Film e Serie")
        try fm.createDirectory(at: root, withIntermediateDirectories: true); try fm.createDirectory(at: dir.appending(path: "cestino"), withIntermediateDirectories: true)
    }
    override func tearDown() { try? fm.removeItem(at: dir) }
    func put(_ paths: String...) throws {
        for p in paths { let u = root.appending(path: p); try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try Data(count: 5000).write(to: u) }
    }
    func rel(_ e: Shelf.Entry) -> [String] { e.paths.map { String($0.dropFirst(root.path.count + 1)) } }

    func testNames() {
        func check(_ n: String, _ t: String, _ y: Int?, _ s: ClosedRange<Int>? = nil, line: UInt = #line) {
            let i = Shelf.info(n); XCTAssertEqual(i.title, t, line: line); XCTAssertEqual(i.year, y, line: line); XCTAssertEqual(i.season, s, line: line)
        }
        check("www.UIndex.org    -    The Furious 2026 1080p AMZN WEB-DL DDP5 1 H 264-KyoGo", "The Furious", 2026)
        check("The.Devil.Wears.Prada.2006.2160p.WEB-DL.x265.mkv", "The Devil Wears Prada", 2006)
        check("Furious (2026) - S01E08 - Hart Island (1080p HULU WEB-DL x265 Ghost).mkv", "Furious", 2026, 1...1)
        check("Blade.Runner.2049.2017.2160p.mkv", "Blade Runner 2049", 2017)
        check("1917 2019 1080p", "1917", 2019)
        check("Dark S01-S03 1080p", "Dark", nil, 1...3)
        check("Stagione 2", "", nil, 2...2); check("S01E01 Pilot.mkv", "", nil, 1...1); check("Specials", "", nil, 0...0)
        check("Nosferatu.mkv", "Nosferatu", nil)
    }

    func testGroups() throws {
        try put("Dark S01-S03 1080p/Season 1/Dark.S01E01.mkv", "Dark S01-S03 1080p/Season 1/Dark.S01E02.mkv", "Dark S01-S03 1080p/Season 2/Dark.S02E01.mkv", "Dark S01-S03 1080p/info.txt",
                "Dark.S03E01.1080p.mkv", "Dark.S03E01.1080p.ita.srt", "Dark.S03E02.1080p.mkv",
                "Serie/Breaking Bad/Season 1/S01E01 Pilot.mkv", "Serie/Breaking Bad/Season 1/02 - Due.mkv",
                "Film/Nosferatu 1922.mkv", "Film/Nosferatu 1922.srt", "Film/ricevuta.pdf",
                "Logan 2017 UHD/Logan 2017 4K.mkv", "Logan 2017 UHD/Featurettes/Making of.mkv", "Logan 2017 UHD/a.nfo", "Logan.2017.1080p.mkv", "documenti/tesi.pdf")
        let e = Shelf.scan(root)
        func one(_ t: String, _ s: Int? = nil) -> Shelf.Entry? { e.first { $0.title == t && $0.season?.lowerBound == s } }
        XCTAssertEqual(e.count, 7, "\(e.map(\.id))")
        XCTAssertEqual(rel(try XCTUnwrap(one("Dark", 1))), ["Dark S01-S03 1080p/Season 1"]); XCTAssertEqual(one("Dark", 1)?.videos, 2)
        XCTAssertEqual(rel(try XCTUnwrap(one("Dark", 2))), ["Dark S01-S03 1080p/Season 2"])
        XCTAssertEqual(rel(try XCTUnwrap(one("Dark", 3))), ["Dark.S03E01.1080p.ita.srt", "Dark.S03E01.1080p.mkv", "Dark.S03E02.1080p.mkv"])
        XCTAssertEqual(rel(try XCTUnwrap(one("Breaking Bad", 1))), ["Serie/Breaking Bad"])   // mai la cartella "Serie"
        XCTAssertEqual(rel(try XCTUnwrap(one("Nosferatu (1922)"))), ["Film/Nosferatu 1922.mkv", "Film/Nosferatu 1922.srt"])
        // Due versioni dello stesso film si scelgono separatamente.
        XCTAssertEqual(Set(e.filter { $0.title == "Logan (2017)" }.map(rel)), [["Logan 2017 UHD"], ["Logan.2017.1080p.mkv"]])
        XCTAssertEqual(e.filter(\.isSeries).count, 4); XCTAssertTrue(e.prefix(4).allSatisfy(\.isSeries))
    }

    func testDelete() async throws {
        try put("Dark S01/Dark.S01E01.mkv", "Dark S02/Dark.S02E01.mkv", "Logan 2017/Logan.2017.mkv")
        let bin = dir.appending(path: "cestino")
        let lib = Library(root: root, data: dir, grace: 0, trash: { try FileManager.default.moveItem(at: $0, to: bin.appending(path: $0.lastPathComponent)) }) { nil }
        let found = await lib.contents(), all = try XCTUnwrap(found)
        // Arrivato un episodio dopo la scelta: quella stagione non si tocca.
        try put("Dark S02/Dark.S02E02.mkv")
        let r = await lib.delete(all.filter(\.isSeries))
        XCTAssertEqual(r.entries.map(\.label), ["Stagione 1"]); XCTAssertEqual(r.problems.count, 1)
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: root.path).sorted(), ["Dark S02", "Logan 2017"])
        XCTAssertTrue(fm.fileExists(atPath: bin.path + "/Dark S01/Dark.S01E01.mkv"))
        try fm.removeItem(at: root); let none = await lib.contents(); XCTAssertNil(none)
    }
}
