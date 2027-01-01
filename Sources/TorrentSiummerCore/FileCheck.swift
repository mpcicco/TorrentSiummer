import Foundation

/// Il nome di un torrent può mentire, i file che contiene no: appena qBittorrent ne conosce l'elenco, controlla che ci sia davvero un video.
/// Guarda solo i download avviati da TorrentSiummer: giochi e programmi aggiunti a mano non vengono toccati.
public actor FileCheck {
    public static let shared = FileCheck(data: Paths.data) { WebAPI() }

    public struct Fake: Sendable { public var name: String, kinds: [String], request: Request }
    struct Pending: Codable { var id = UUID(); var name: String, link: String, hash: String?, request: Request, from: Date, to: Date }
    enum Verdict: Equatable { case fake([String]), ok(skip: [Int]) }

    private let pendingFile: URL, fakesFile: URL
    private let api: @Sendable () -> WebAPI?
    private var pending: [Pending]
    /// Hash (o link) dei falsi già incontrati: non vengono più proposti.
    private(set) var fakes: [String]

    init(data: URL, api: @escaping @Sendable () -> WebAPI?) {
        self.api = api
        pendingFile = data.appending(path: "controllo.json"); fakesFile = data.appending(path: "falsi.json")
        pending = (try? JSONDecoder().decode([Pending].self, from: Data(contentsOf: pendingFile))) ?? []
        fakes = (try? JSONDecoder().decode([String].self, from: Data(contentsOf: fakesFile))) ?? []
    }

    // MARK: Regole

    // Si elenca ciò che è ammesso, non ciò che è vietato: le estensioni pericolose sono troppe e ne nascono di nuove.
    // WMV e ASF mancano apposta: possono aprire pagine web, e in 1080p non li usa nessuno.
    static let video: Set<String> = ["mkv", "mp4", "m4v", "avi", "mov", "ts", "m2ts", "mts", "mpg", "mpeg", "webm", "vob", "ogm", "divx"]
    static let extras: Set<String> = ["srt", "sub", "idx", "ass", "ssa", "vtt", "sup", "smi", "mka", "ac3", "eac3", "dts", "aac", "flac", "mp3",
                                      "nfo", "txt", "jpg", "jpeg", "png", "webp", "sfv", "md5"]

    static func kind(_ name: String) -> String {
        let file = (name.split(separator: "/").last.map(String.init) ?? name).trimmingCharacters(in: .whitespaces).lowercased()
        return file.contains(".") ? String(file.split(separator: ".", omittingEmptySubsequences: false).last!) : ""
    }

    /// Falso se i video non sono almeno metà del peso: un archivio con accanto un piccolo "sample.mkv" non basta.
    static func judge(_ files: [WebAPI.File]) -> Verdict {
        let total = files.reduce(0) { $0 + $1.size }
        let videos = files.filter { video.contains(kind($0.name)) }.reduce(0) { $0 + $1.size }
        let odd = files.filter { !video.contains(kind($0.name)) && !extras.contains(kind($0.name)) }
        if videos == 0 || videos * 2 < total {
            var kinds: [String] = []
            for f in (odd.isEmpty ? files : odd).sorted(by: { $0.size > $1.size }) where !kinds.contains(kind(f.name)) { kinds.append(kind(f.name)) }
            return .fake(kinds.filter { !$0.isEmpty }.prefix(3).map { "." + $0 })
        }
        return .ok(skip: odd.map(\.index))
    }

    // MARK: Controllo

    public var isWaiting: Bool { !pending.isEmpty }
    /// Subito dopo l'invio controlla spesso, così un falso non fa in tempo a scaricarsi; poi con calma.
    public var pause: Duration { pending.contains { $0.to.timeIntervalSinceNow > -120 } ? .seconds(1) : .seconds(20) }

    /// `from` è il momento prima dell'invio: distingue i download nuovi da quelli che l'utente aveva già.
    public func expect(_ releases: [Release], _ request: Request, from: Date) {
        pending += releases.map { Pending(name: $0.name, link: $0.link, hash: $0.infoHash, request: Self.narrowed(request, $0), from: from.addingTimeInterval(-2), to: .now.addingTimeInterval(20)) }
        save()
    }

    /// Per sostituire un episodio falso basta cercare quello, non tutta la stagione.
    static func narrowed(_ r: Request, _ release: Release) -> Request {
        var wanted = r.wanted
        switch release.content {
        case .episodes(let s, let e) where r.title.isSeries: wanted = .episodes(season: s, Array(e))
        case .seasons(let s) where r.title.isSeries: wanted = .seasons(Array(s))
        default: break
        }
        return Request(title: r.title, wanted: wanted, mode: r.mode, language: r.language, subsIta: r.subsIta == true)
    }

    /// Un giro di controllo. Restituisce i falsi appena tolti.
    public func check() async -> [Fake] {
        guard !pending.isEmpty, let api = api(), let list = try? await api.torrents() else { return [] }
        var found: [Fake] = []
        for p in pending {
            guard let t = match(p, list) else {
                if p.to.timeIntervalSinceNow < -600 { drop(p) }   // tolto dall'utente, o c'era già
                continue
            }
            // Vuoto finché il magnet non ha trovato qualcuno che gli dica cosa contiene.
            guard let files = try? await api.files(t.hash), !files.isEmpty else { continue }
            switch Self.judge(files) {
            case .ok(let skip):
                if !skip.isEmpty, (try? await api.skip(t.hash, skip)) == nil { continue }
            case .fake(let kinds):
                guard (try? await api.remove(t.hash, files: true)) != nil else { continue }
                fakes = (fakes + [p.hash ?? p.link]).suffix(2000)
                try? JSONEncoder().encode(fakes).write(to: fakesFile, options: .atomic)
                found.append(Fake(name: p.name, kinds: kinds, request: p.request))
            }
            drop(p)
        }
        return found
    }

    /// Hash dei download ancora da controllare.
    func held(_ list: [WebAPI.Torrent]) -> Set<String> { Set(pending.compactMap { match($0, list)?.hash }) }

    private func match(_ p: Pending, _ list: [WebAPI.Torrent]) -> WebAPI.Torrent? {
        let new = list.filter { ($0.added_on ?? 0) >= p.from.timeIntervalSince1970 }
        if let h = p.hash { return new.first { $0.hash == h || $0.infohash_v1 == h } }
        // Link senza hash: è quello comparso subito dopo l'invio. Se ce n'è più d'uno, nel dubbio non si tocca nulla.
        let others = Set(pending.compactMap(\.hash))
        let c = new.filter { ($0.added_on ?? 0) <= p.to.timeIntervalSince1970 && !others.contains($0.hash) && !others.contains($0.infohash_v1 ?? "") }
        return c.count == 1 ? c[0] : nil
    }

    private func drop(_ p: Pending) { pending.removeAll { $0.id == p.id }; save() }
    private func save() { try? JSONEncoder().encode(pending).write(to: pendingFile, options: .atomic) }
}
