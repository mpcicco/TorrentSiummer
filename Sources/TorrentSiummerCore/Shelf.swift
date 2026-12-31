import Foundation

/// Cosa c'è nella cartella di film e serie: un film alla volta, le serie una stagione alla volta.
public enum Shelf {
    public struct Entry: Identifiable, Equatable, Sendable {
        public let id: String, title: String
        public let isSeries: Bool, season: ClosedRange<Int>?
        public let videos: Int, size: Int64, quality: String
        public var downloading = false
        /// Ciò che va nel Cestino: cartelle intere solo se contengono soltanto questo titolo.
        let paths: [String]

        public var label: String {
            guard isSeries else { return title }
            guard let season else { return "Stagione non indicata" }
            return season.count > 1 ? "Stagioni \(season.lowerBound)-\(season.upperBound)" : season.lowerBound == 0 ? "Speciali" : "Stagione \(season.lowerBound)"
        }
    }

    // MARK: Nomi

    struct Info: Equatable { var title = "", year: Int?, season: ClosedRange<Int>?, strong = false }

    private static let seasonStart = rx(#"^(?:s\d|\d{1,2}x\d|season|stagion|temporada|saison|staffel|\d{1,2} ?(?:st|nd|rd|th|a|ª)?[ ]+(?:season|stagione))"#)
    private static let bracket = rx(#"^\s*\[[^\]]*\]\s*(?=\S)"#)
    private static let specials = rx(#"^\s*(?:specials?|speciali)\s*$"#)

    /// `strong` = il nome dice da solo di che opera si tratta: ha anno, stagione o dati tecnici.
    static func info(_ name: String) -> Info {
        if name.has(specials) { return Info(season: 0...0, strong: true) }
        var s = name.removing(Matcher.extensionEnd, with: "").removing(Matcher.site, with: "").removing(bracket, with: "")
        s = s.replacingOccurrences(of: ".", with: " ").replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces)
        var out = Info()
        switch Release.parseContent(s.lowercased()) {
        case .seasons(let r): out.season = r
        case .episodes(let n, _): out.season = n...n
        default: break
        }
        let ns = s as NSString, full = NSRange(location: 0, length: ns.length)
        func blank(_ end: Int) -> Bool { titleTokens(ns.substring(to: end)).isEmpty }
        var end = ns.length
        for m in Matcher.technical.matches(in: s, range: full) {
            if !blank(m.range.location) { end = m.range.location; out.strong = true; break }
            // "S01E02 Titolo dell'episodio": il nome della serie sta nella cartella.
            if out.season != nil, ns.substring(with: m.range).has(seasonStart) { out.strong = true; return out }
        }
        // L'ultimo anno prima dei dati tecnici: "Blade Runner 2049 2017".
        if let y = Matcher.yearRx.matches(in: s, range: NSRange(location: 0, length: end)).last(where: { !blank($0.range.location) }) {
            out.year = Int(ns.substring(with: y.range(at: 1))); end = y.range.location; out.strong = true
        }
        out.title = ns.substring(to: end).split(separator: " ").joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " -–—([{,"))
        return out
    }

    // MARK: Lettura

    private struct Video { var path: [String], info: Info; var key: String }

    static func scan(_ root: URL, downloading: [String] = []) -> [Entry] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey]
        let base = root.standardizedFileURL.path, fm = FileManager.default
        // L'elenco arriva con il percorso reale ("/private/var…"), che può essere diverso da quello scelto.
        guard let real = realpath(base, nil).map({ p in defer { free(p) }; return String(cString: p) }),
              let walk = fm.enumerator(at: URL(fileURLWithPath: real), includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        var files: [(path: [String], size: Int64)] = [], known: [String: Info] = [:]
        for case let u as URL in walk {
            guard let v = try? u.resourceValues(forKeys: Set(keys)), v.isRegularFile == true, u.path.hasPrefix(real + "/") else { continue }
            files.append((u.path.dropFirst(real.count + 1).split(separator: "/").map(String.init), Int64(v.totalFileAllocatedSize ?? 0)))
        }
        func look(_ n: String) -> Info { if let i = known[n] { return i }; let i = info(n); known[n] = i; return i }

        let videos = files.filter { FileCheck.video.contains(FileCheck.kind(plain($0.path.last!))) }.map { f -> Video in
            var i = look(plain(f.path.last!))
            let up = f.path.dropLast().reversed().map(look)   // dalla cartella più vicina in su
            if i.season == nil { i.season = up.first { $0.season != nil }?.season }
            if !i.strong || i.title.isEmpty, let d = up.first(where: { $0.strong && !$0.title.isEmpty }) ?? (i.season == nil ? nil : up.first { !$0.title.isEmpty }) {
                i.title = d.title; i.year = d.year
            }
            if i.title.isEmpty { i.title = plain(f.path.last!) }
            if i.year == nil { i.year = up.first { titleTokens($0.title) == titleTokens(i.title) && $0.year != nil }?.year }
            let season = i.season.map { "|\($0.lowerBound)-\($0.upperBound)" } ?? ""
            return Video(path: f.path, info: i, key: titleTokens(i.title).joined(separator: " ") + "|\(i.year ?? 0)" + season)
        }

        /// Per ogni cartella, i titoli che contiene.
        var inside: [String: Set<String>] = [:]
        for v in videos { for n in 1..<max(1, v.path.count) { inside[v.path.prefix(n).joined(separator: "/"), default: []].insert(v.key) } }

        /// La cartella più alta che parla di questo titolo e contiene solo lui, altrimenti il file da solo.
        func place(_ v: Video) -> String {
            var best = v.path.joined(separator: "/")
            let mine = titleTokens(v.info.title)
            for n in stride(from: v.path.count - 1, to: 0, by: -1) {
                let dir = v.path.prefix(n).joined(separator: "/")
                guard inside[dir]?.count == 1 else { break }
                let d = look(v.path[n - 1])
                if d.title.isEmpty ? d.season != nil : titleTokens(d.title).starts(with: mine) { best = dir }
            }
            return best
        }

        struct Group { var first: Video, videos = 0, places: Set<String> = [] }
        var groups: [String: Group] = [:]
        for v in videos {
            let p = place(v), id = v.info.season == nil ? "film|" + p : "serie|" + v.key
            groups[id, default: Group(first: v)].videos += 1
            groups[id]!.places.insert(p)
        }

        let entries = groups.map { id, g -> Entry in
            var size: Int64 = 0, paths = g.places
            for f in files {
                let p = f.path.joined(separator: "/")
                if g.places.contains(where: { p == $0 || p.hasPrefix($0 + "/") }) { size += f.size }
                // Sottotitoli e simili accanto a un video sciolto: "Film.mkv", "Film.it.srt".
                else if FileCheck.extras.contains(FileCheck.kind(p)), g.places.contains(where: { FileCheck.video.contains(FileCheck.kind(plain($0))) && p.hasPrefix(stem(plain($0)) + ".") }) { size += f.size; paths.insert(p) }
            }
            let full = paths.sorted().map { base + "/" + $0 }, i = g.first.info
            let names = g.first.path.reversed().map { Release(name: plain($0), link: "", size: 0, seeds: 0) }
            return Entry(id: id, title: i.title + (i.year.map { " (\($0))" } ?? ""), isSeries: i.season != nil, season: i.season, videos: g.videos, size: size,
                         quality: names.first { $0.resolution > 0 }?.qualityLabel ?? "",
                         downloading: downloading.contains { d in full.contains { overlaps($0, d) } }, paths: full)
        }

        // Prima le serie, poi i film; in ognuno ciò che occupa di più sta in alto, le stagioni in ordine.
        var total: [String: Int64] = [:]
        for e in entries where e.isSeries { total[e.title, default: 0] += e.size }
        return entries.sorted { a, b in
            if a.isSeries != b.isSeries { return a.isSeries }
            if a.isSeries, a.title == b.title { return (a.season!.lowerBound, a.season!.upperBound) < (b.season!.lowerBound, b.season!.upperBound) }
            let x = a.isSeries ? total[a.title]! : a.size, y = b.isSeries ? total[b.title]! : b.size
            return x == y ? (a.title, a.id) < (b.title, b.id) : x > y
        }
    }

    /// qBittorrent può aggiungere ".!qB" ai file non finiti.
    private static func plain(_ n: String) -> String { n.hasSuffix(".!qB") ? String(n.dropLast(4)) : n }
    private static func stem(_ p: String) -> String { (p as NSString).deletingPathExtension }
    /// Uno dei due percorsi contiene l'altro, o sono lo stesso.
    static func overlaps(_ a: String, _ b: String) -> Bool { contains(a, b) || contains(b, a) }
    static func contains(_ dir: String, _ p: String) -> Bool {
        let d = dir.precomposedStringWithCanonicalMapping, q = p.precomposedStringWithCanonicalMapping
        return q == d || q.hasPrefix(d + "/")
    }
}

// MARK: Eliminazione

extension Library {
    public struct Deleted: Sendable { public var entries: [Shelf.Entry] = [], problems: [String] = [] }

    /// nil se la cartella non c'è o non si può leggere.
    public func contents() async -> [Shelf.Entry]? {
        guard Self.volume(of: root) != nil else { return nil }
        let busy = ((try? await api()?.torrents()) ?? []).filter { $0.state.hasSuffix("DL") || ["downloading", "allocating"].contains($0.state) }
        return Shelf.scan(root, downloading: busy.map { Self.resolved($0.content_path) }.filter { $0 != root.path })
    }

    /// Sposta nel Cestino e toglie da qBittorrent. Non cancella mai niente direttamente.
    public func delete(_ chosen: [Shelf.Entry]) async -> Deleted {
        var out = Deleted(), gone: [String] = []
        let api = api()
        // I percorsi si leggono prima: dopo, i collegamenti simbolici non si possono più seguire.
        let torrents = ((try? await api?.torrents()) ?? []).map { ($0, Self.resolved($0.content_path), Self.resolved($0.save_path ?? "/")) }
        let now = Shelf.scan(root)
        for e in chosen {
            // Se nel frattempo è arrivato o sparito qualcosa, non è più quello che l'utente ha scelto.
            guard let n = now.first(where: { $0.id == e.id }), n.paths == e.paths, n.videos == e.videos, e.paths.allSatisfy({ $0.hasPrefix(root.path + "/") }) else {
                out.problems.append("\(e.isSeries ? e.title + ", " + e.label : e.title): è cambiato nel frattempo, riprova."); continue
            }
            var ok = true
            for p in e.paths {
                do { try trash(URL(fileURLWithPath: p)); gone.append(p) }
                catch { ok = false; out.problems.append("\((p as NSString).lastPathComponent): \(error.localizedDescription)") }
            }
            if ok { out.entries.append(e) }
        }
        guard let api, !gone.isEmpty else { return out }
        for (t, content, save) in torrents where gone.contains(where: { Shelf.overlaps($0, content) }) {
            if gone.contains(where: { Shelf.contains($0, content) }) { await drop(t, api); continue }
            // Tolta solo una parte, per esempio una stagione da una raccolta: il resto continua a essere condiviso.
            guard let files = try? await api.files(t.hash) else { continue }
            let lost = Set(files.filter { f in gone.contains { Shelf.contains($0, save + "/" + f.name) } }.map(\.index))
            guard !lost.isEmpty else { continue }
            if files.contains(where: { !lost.contains($0.index) && FileCheck.video.contains(FileCheck.kind($0.name)) }) { try? await api.skip(t.hash, lost.sorted()) }
            else { await drop(t, api) }
        }
        return out
    }

    private static func resolved(_ p: String) -> String { URL(fileURLWithPath: p).resolvingSymlinksInPath().standardizedFileURL.path }
}

public enum Trash {
    public enum Problem: Error { case notAllowed, failed(String) }

    // Il Cestino è protetto da macOS: lo svuota il Finder, che chiede il permesso la prima volta.
    // La conferma è già stata data in TorrentSiummer, quindi la sua si salta e poi si rimette com'era.
    static let script = """
    tell application "Finder"
        set w to warns before emptying of trash
        set warns before emptying of trash to false
        try
            with timeout of 1800 seconds
                empty trash
            end timeout
        on error m number n
            set warns before emptying of trash to w
            error m number n
        end try
        set warns before emptying of trash to w
    end tell
    """

    public static func empty() async throws {
        try await Task.detached {
            let p = Process(), err = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript"); p.arguments = ["-e", script]
            p.standardOutput = FileHandle.nullDevice; p.standardError = err
            do { try p.run() } catch { throw Problem.failed(error.localizedDescription) }
            let text = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            p.waitUntilExit()
            guard p.terminationStatus != 0 else { return }
            throw text.contains("-1743") ? Problem.notAllowed : .failed(text)
        }.value
    }
}
