import Foundation

public enum Paths {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    public static let nova = home.appending(path: "Library/Application Support/qBittorrent/nova3")
    public static let data: URL = {
        let u = home.appending(path: "Library/Application Support/TorrentSiummer")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    static func qbtSetting(_ key: String) -> String? {
        for f in ["qBittorrent.ini", "qBittorrent.conf"] {
            guard let s = try? String(contentsOf: home.appending(path: ".config/qBittorrent/\(f)"), encoding: .utf8) else { continue }
            if let l = s.split(separator: "\n").first(where: { $0.hasPrefix(key + "=") }) { return unquote(String(l.dropFirst(key.count + 1))) }
        }
        return nil
    }
    /// Nel file di qBittorrent i valori con virgole o simili sono tra virgolette, con \\ e \" al loro interno.
    static func unquote(_ v: String) -> String? {
        guard v.count >= 2, v.hasPrefix("\""), v.hasSuffix("\"") else { return v.isEmpty ? nil : v }
        return String(v.dropFirst().dropLast()).replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\\\", with: "\\")
    }
}

/// Esegue i plugin di ricerca di qBittorrent, uno per processo, così quelli lenti non bloccano gli altri.
public actor Engines {
    public static let shared = Engines()
    static let ignored: Set<String> = ["__init__", "audiobookbay", "fitgirl_repacks", "smallgames", "nyaasi", "subsplease"]
    static let deadline = 12
    // Carica i plugin direttamente: nova2.py cambia tra una versione e l'altra di qBittorrent, i plugin no.
    // SIGALRM chiude il processo da solo allo scadere: niente processi orfani.
    static let runner = """
    import sys, signal, socket, importlib, urllib.parse
    signal.alarm(int(sys.argv[4])); socket.setdefaulttimeout(int(sys.argv[4]) - 2)
    sys.path.insert(0, sys.argv[1])
    import helpers
    if hasattr(helpers, 'enable_socks_proxy'): helpers.enable_socks_proxy(True)
    engine = getattr(importlib.import_module('engines.' + sys.argv[2]), sys.argv[2])()
    engine.search(urllib.parse.quote(sys.argv[3]), 'all')
    """

    struct Health: Codable { var failures = 0; var last = Date.distantPast }
    private var health: [String: Health]
    private let healthFile = Paths.data.appending(path: "fonti.json")

    init() { health = (try? JSONDecoder().decode([String: Health].self, from: Data(contentsOf: healthFile))) ?? [:] }

    /// I plugin utili installati in qBittorrent.
    static func installed() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: Paths.nova.appending(path: "engines").path)) ?? []
        return files.filter { $0.hasSuffix(".py") }.map { String($0.dropLast(3)) }.filter { !ignored.contains($0) }.sorted()
    }

    /// Le fonti che falliscono tre volte di fila si riprovano solo ogni tre giorni.
    func available() -> [String] {
        Self.installed().filter { e in
            guard let h = health[e], h.failures >= 3 else { return true }
            return Date().timeIntervalSince(h.last) > 3 * 86400
        }
    }

    public struct Result: Sendable { public var releases: [Release]; public var answered: Set<String> }

    /// `only` limita alle fonti che hanno già risposto, per le ricerche successive.
    public func search(_ queries: [String], only: Set<String>? = nil) async -> Result {
        guard let python = Python.path else { return Result(releases: [], answered: []) }
        let jobs = available().filter { only?.contains($0) ?? true }.flatMap { e in queries.map { (e, $0) } }
        var raw: [Release] = [], ok = Set<String>(), tried = Set<String>()
        await withTaskGroup(of: (String, [Release]?).self) { g in
            var it = jobs.makeIterator()
            func next() { if let (e, q) = it.next() { g.addTask { (e, await Self.run(e, q, python: python)) } } }
            for _ in 0..<16 { next() }
            for await (e, r) in g {
                tried.insert(e)
                if let r { ok.insert(e); raw += r }
                next()
            }
        }
        // Se non risponde nessuno è la rete, non le fonti.
        if !ok.isEmpty, only == nil {
            for e in tried { health[e] = ok.contains(e) ? Health() : Health(failures: (health[e]?.failures ?? 0) + 1, last: Date()) }
            try? JSONEncoder().encode(health).write(to: healthFile, options: .atomic)
        }
        var byKey: [String: Release] = [:]
        for r in raw {
            let k = r.infoHash ?? r.link
            if let old = byKey[k] { byKey[k]!.seeds = max(old.seeds, r.seeds) } else { byKey[k] = r }
        }
        let fakes = Set(await FileCheck.shared.fakes)
        return Result(releases: byKey.values.filter { !fakes.contains($0.infoHash ?? $0.link) }, answered: ok)
    }

    /// nil = la fonte non ha risposto.
    static func run(_ engine: String, _ query: String, python: String) async -> [Release]? {
        await withCheckedContinuation { c in
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process(), out = Pipe()
                p.executableURL = URL(fileURLWithPath: python)
                p.arguments = ["-I", "-B", "-c", runner, Paths.nova.path, engine, query, String(deadline)]
                p.standardOutput = out; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
                do { try p.run() } catch { return c.resume(returning: nil) }
                let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                p.waitUntilExit()
                let rows = parse(text)
                let failed = p.terminationStatus != 0 || text.contains("Connection error") || text.contains("api key error")
                c.resume(returning: rows.isEmpty && failed ? nil : rows)
            }
        }
    }

    static func parse(_ text: String) -> [Release] {
        text.split(separator: "\n").compactMap { line in
            let f = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard f.count >= 6, let size = Int64(f[2]), size > 0, let seeds = Int(f[3]), seeds >= 0,
                  f[0].hasPrefix("magnet:") || f[0].hasPrefix("https://") || f[0].hasPrefix("http://") else { return nil }
            return Release(name: f[1], link: f[0], size: size, seeds: seeds, site: f[5])
        }
    }
}
