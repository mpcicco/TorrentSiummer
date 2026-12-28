import CryptoKit
import Foundation

/// Aggiornamenti presi dalle release pubbliche su GitHub: nessun server, nessun dato inviato oltre alla richiesta.
public enum Updater {
    public struct Update: Equatable, Sendable { public var version: String, zip: URL, sha256: String? }

    public enum Failure: LocalizedError {
        case notWritable, corrupted
        public var errorDescription: String? {
            self == .notWritable ? "TorrentSiummer non può sostituirsi da qui. Spostalo nella cartella Applicazioni, riaprilo e riprova."
                : "Il file scaricato non è valido. La versione che hai è rimasta al suo posto."
        }
    }

    public static let page = URL(string: "https://github.com/mpcicco/TorrentSiummer/releases/latest")!
    static let feed = URL(string: "https://api.github.com/repos/mpcicco/TorrentSiummer/releases/latest")!
    static let bundleID = "it.torrentsiummer.app"

    /// nil = già aggiornato. Lancia un errore se GitHub non risponde.
    public static func check(current: String) async throws -> Update? {
        var r = URLRequest(url: feed, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (d, resp) = try await URLSession.shared.data(for: r)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return parse(d, current: current)
    }

    static func parse(_ d: Data, current: String) -> Update? {
        struct Release: Decodable { struct Asset: Decodable { var name: String, browser_download_url: URL, digest: String? }; var tag_name: String, assets: [Asset] }
        guard let r = try? JSONDecoder().decode(Release.self, from: d), let a = r.assets.first(where: { $0.name == "TorrentSiummer.zip" }) else { return nil }
        let v = r.tag_name.hasPrefix("v") ? String(r.tag_name.dropFirst()) : r.tag_name
        guard isNewer(v, than: current) else { return nil }
        return Update(version: v, zip: a.browser_download_url, sha256: a.digest.flatMap { $0.hasPrefix("sha256:") ? String($0.dropFirst(7)) : nil })
    }

    /// Confronta numero per numero: 1.10 è dopo 1.9. Le versioni non numeriche (es. "2.0-beta") non si propongono.
    static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ s: String) -> [Int]? { let p = s.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }; return p.contains(nil) ? nil : p.compactMap { $0 } }
        guard let x = parts(a), let y = parts(b) else { return false }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }

    /// Scarica, controlla e mette la nuova versione al posto di `app`. Se qualcosa va storto la vecchia resta dov'era.
    public static func install(_ u: Update, at app: URL) async throws {
        let fm = FileManager.default
        guard !app.path.contains("/AppTranslocation/"), fm.isWritableFile(atPath: app.deletingLastPathComponent().path) else { throw Failure.notWritable }
        let (file, resp) = try await URLSession.shared.download(from: u.zip)
        defer { try? fm.removeItem(at: file) }
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        // Sullo stesso disco dell'app, così lo scambio è un semplice spostamento.
        let work = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        defer { try? fm.removeItem(at: work) }
        try swap(zip: file, u, app: app, work: work)
    }

    static func swap(zip: URL, _ u: Update, app: URL, work: URL) throws {
        let fm = FileManager.default
        if let want = u.sha256 {
            let got = SHA256.hash(data: try Data(contentsOf: zip, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
            guard got == want.lowercased() else { throw Failure.corrupted }
        }
        let new = work.appending(path: "nuova/TorrentSiummer.app"), old = work.appending(path: "vecchia.app")
        guard try QBittorrent.sh("/usr/bin/ditto", ["-x", "-k", zip.path, work.appending(path: "nuova").path]) == 0,
              try QBittorrent.sh("/usr/bin/codesign", ["--verify", "--strict", new.path]) == 0,
              let info = NSDictionary(contentsOf: new.appending(path: "Contents/Info.plist")),
              info["CFBundleIdentifier"] as? String == bundleID, info["CFBundleShortVersionString"] as? String == u.version else { throw Failure.corrupted }
        do { try fm.moveItem(at: app, to: old) } catch { throw Failure.notWritable }
        do { try fm.moveItem(at: new, to: app) } catch { try? fm.moveItem(at: old, to: app); throw Failure.notWritable }
    }

    /// Riapre l'app appena quella in esecuzione si è chiusa.
    public static func relaunchAfterExit(_ app: URL) throws {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", #"while kill -0 "$1" 2>/dev/null; do sleep 0.2; done; open "$2""#, "sh", String(ProcessInfo.processInfo.processIdentifier), app.path]
        try p.run()
    }
}
