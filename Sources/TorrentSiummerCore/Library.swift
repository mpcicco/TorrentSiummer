import Foundation

/// Tiene d'occhio la cartella di film e serie: ciò che l'utente elimina da lì viene tolto anche da qBittorrent.
/// Nel dubbio non tocca nulla: conta come eliminato solo ciò che ha visto con i suoi occhi e che non è stato spostato o rinominato.
public actor Library {
    struct Seen: Codable { var name: String, path: String, bookmark: Data, volume: String, missingSince: Date? = nil }
    struct Removed: Codable { var name: String, magnet: String?, date: Date }
    enum Fate { case present, moved, deleted, unknown }

    let root: URL, seenFile: URL, logFile: URL, grace: TimeInterval
    let api: @Sendable () -> WebAPI?
    let trash: @Sendable (URL) throws -> Void   // sostituibile nelle prove
    private var seen: [String: Seen]
    private var stream: FSEventStreamRef?, pending: Task<Void, Never>?, scanning = false, again = false

    public init(root: URL) { self.init(root: root, data: Paths.data, grace: 15) { WebAPI() } }
    init(root: URL, data: URL, grace: TimeInterval, trash: @escaping @Sendable (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }, api: @escaping @Sendable () -> WebAPI?) {
        self.root = root.resolvingSymlinksInPath(); self.grace = grace; self.api = api; self.trash = trash
        seenFile = data.appending(path: "libreria.json"); logFile = data.appending(path: "rimossi.json")
        seen = (try? JSONDecoder().decode([String: Seen].self, from: Data(contentsOf: seenFile))) ?? [:]
    }

    // MARK: Sorveglianza

    public func start() {
        guard stream == nil else { return }
        var ctx = FSEventStreamContext(version: 0, info: Unmanaged.passRetained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let cb: FSEventStreamCallback = { _, info, _, _, _, _ in
            let me = Unmanaged<Library>.fromOpaque(info!).takeUnretainedValue()
            Task { await me.scanSoon(0) }
        }
        // Raggruppa gli eventi: durante un download ne arrivano di continuo.
        guard let s = FSEventStreamCreate(nil, cb, &ctx, [root.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 5, FSEventStreamCreateFlags(kFSEventStreamCreateFlagWatchRoot)) else {
            Unmanaged<Library>.fromOpaque(ctx.info!).release(); return
        }
        FSEventStreamSetDispatchQueue(s, .global(qos: .utility)); FSEventStreamStart(s); stream = s
        scanSoon(0)
    }
    public func stop() {
        pending?.cancel(); pending = nil
        guard let s = stream else { return }
        FSEventStreamStop(s); FSEventStreamInvalidate(s); FSEventStreamRelease(s); stream = nil
        Unmanaged.passUnretained(self).release()
    }
    /// Dopo l'avvio di qBittorrent passa qualche secondo prima che risponda: riprova finché non risponde.
    public func qBittorrentStarted() async {
        for _ in 0..<30 where stream != nil {
            if await scan() { return }
            try? await Task.sleep(for: .seconds(2))
        }
    }
    private func scanSoon(_ delay: TimeInterval) {
        pending?.cancel()
        pending = Task { try? await Task.sleep(for: .seconds(delay)); if !Task.isCancelled { await scan() } }
    }

    // MARK: Controllo

    /// true se qBittorrent ha risposto.
    @discardableResult func scan() async -> Bool {
        if scanning { again = true; return true }
        scanning = true
        defer { scanning = false; if again { again = false; scanSoon(1) } }
        guard let api = api(), let list = try? await api.torrents() else { return false }
        guard let volume = Self.volume(of: root) else { return true }   // disco scollegato o cartella non leggibile
        var next: [String: Seen] = [:], waiting = false
        for t in list {
            let path = URL(fileURLWithPath: t.content_path).standardizedFileURL.path
            guard isInside(path) else { continue }
            guard Self.missing(path) else {
                if let old = seen[t.hash], old.path == path, old.volume == volume { next[t.hash] = old; next[t.hash]!.missingSince = nil }
                else if let b = try? URL(fileURLWithPath: path).bookmarkData() { next[t.hash] = Seen(name: t.name, path: path, bookmark: b, volume: volume) }
                continue
            }
            guard var s = seen[t.hash] else { continue }   // mai visto: può essere un download appena aggiunto
            if s.path == path, t.state != "moving", fate(s, volume) == .deleted {
                // Un attimo di attesa, per chi annulla subito l'eliminazione.
                let since = s.missingSince ?? .now
                s.missingSince = since
                if Date.now.timeIntervalSince(since) >= grace {
                    if (try? await api.remove(t.hash)) != nil { log(t); continue }
                }
                waiting = true
            } else { s.missingSince = nil }
            next[t.hash] = s
        }
        seen = next
        try? JSONEncoder().encode(seen).write(to: seenFile, options: .atomic)
        if waiting { scanSoon(max(1, grace)) }
        return true
    }

    private func isInside(_ path: String) -> Bool {
        let p = URL(fileURLWithPath: path).resolvingSymlinksInPath().path.precomposedStringWithCanonicalMapping
        return p.hasPrefix(root.path.precomposedStringWithCanonicalMapping + "/")
    }

    func fate(_ s: Seen, _ volume: String) -> Fate {
        guard s.volume == volume else { return .unknown }
        guard Self.missing(s.path) else { return .present }
        var stale = false
        // Il segnalibro segue il file anche se è stato spostato o rinominato.
        guard let now = try? URL(resolvingBookmarkData: s.bookmark, options: [.withoutUI, .withoutMounting], bookmarkDataIsStale: &stale) else { return .deleted }
        let p = now.path
        if p.contains("/.Trash/") || p.contains("/.Trashes/") { return .deleted }
        return p == s.path || Self.missing(p) ? .deleted : .moved
    }

    /// Solo se il sistema dice proprio che non esiste: senza permessi di lettura la risposta è un'altra.
    static func missing(_ path: String) -> Bool { var st = stat(); return lstat(path, &st) != 0 && errno == ENOENT }

    /// nil se la cartella non c'è o non si può leggere.
    static func volume(of root: URL) -> String? {
        guard (try? FileManager.default.contentsOfDirectory(atPath: root.path)) != nil,
              let v = try? URL(fileURLWithPath: root.path).resourceValues(forKeys: [.volumeUUIDStringKey, .volumeURLKey]) else { return nil }
        return v.volumeUUIDString ?? v.volume?.path
    }

    /// Toglie subito un download i cui file sono stati eliminati da TorrentSiummer.
    func drop(_ t: WebAPI.Torrent, _ api: WebAPI) async {
        if (try? await api.remove(t.hash)) != nil { seen[t.hash] = nil; log(t) }
    }

    /// Per rimediare a un errore: nome e magnet degli ultimi download tolti.
    private func log(_ t: WebAPI.Torrent) {
        let old = (try? JSONDecoder().decode([Removed].self, from: Data(contentsOf: logFile))) ?? []
        try? JSONEncoder().encode((old + [Removed(name: t.name, magnet: t.magnet_uri, date: .now)]).suffix(200)).write(to: logFile, options: .atomic)
    }
}
