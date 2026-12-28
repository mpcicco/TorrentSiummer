import Foundation

public struct Plan: Sendable {
    public var releases: [Release]
    public var notes: [String] = []
    public var totalSize: Int64 { releases.reduce(0) { $0 + $1.size } }
    public init(_ r: [Release], notes: [String] = []) { releases = r; self.notes = notes }
}

public enum Outcome: Sendable {
    case found(Plan)
    case fewSeeds(Plan)      // qualità giusta, ma sotto il minimo di seed
    case onlyCam             // esistono solo versioni registrate al cinema
    case nothing
}

/// Regole di scelta: nessun accesso a rete o disco, così sono verificabili.
public struct Picker: Sendable {
    public let title: Title, mode: Mode, language: String?
    public var maxSize: Int64?
    let now: Date
    let names: [[String]]

    public init(title: Title, mode: Mode, language: String?, maxSize: Int64? = nil, now: Date = Date()) {
        self.title = title; self.mode = mode; self.language = language; self.maxSize = maxSize; self.now = now
        var n = [titleTokens(title.name)]
        // Il testo digitato vale come titolo alternativo, ma non se è solo un pezzo del nome.
        if let t = title.typed.map(titleTokens), !t.isEmpty, !n[0].starts(with: t) { n.append(t) }
        names = n
    }

    // MARK: Filtri

    static let markers = rx(#"^((19|20)\d\d|s\d{1,2}(e\d+.*)?|\d{1,2}x\d{2,3}|seasons?|stagion[ei]|complete|completa|the|\d{3,4}[pi]|4k|uhd|us|uk|remastered|restored|extended|unrated|uncut|directors|theatrical|final|imax|criterion|special|ultimate|proper|repack|hybrid|remux|bluray|bdrip|brrip|web|webrip|webdl|hdtv|hdrip|hdr|dv|multi|ita|eng|ts|hdts|cam|hdcam|telesync)$"#)

    public func matches(_ r: Release) -> Bool {
        let clean = r.name.removing(rx(#"^\s*(\[[^\]]*\]|www\.\S+)[\s\-]*"#), with: "")
        let t = titleTokens(clean)
        guard let n = names.first(where: { t.starts(with: $0) }) else { return false }
        let rest = Array(t.dropFirst(n.count))
        guard let next = rest.first, next.has(Self.markers) else { return false }
        let year = rest.first { $0.has(rx(#"^(19|20)\d\d$"#)) }.flatMap { Int($0) }
        if title.isSeries {
            if r.content == .none { return false }
            if next == "us" || next == "uk", let c = title.country?.lowercased() { return c.contains(next == "us" ? "united states" : "united kingdom") }
            // L'anno subito dopo il titolo distingue i remake.
            if let y = Int(next), y > 1900, let mine = title.year { return abs(y - mine) <= 1 || r.content != .none && y > mine && rest.count > 1 && !rest[1].has(rx(#"^s\d"#)) }
            return true
        }
        guard r.content == .none || r.content == .wholeSeries, let y = year, let mine = title.year else { return false }
        return abs(y - mine) <= 1
    }

    func languageOK(_ r: Release) -> Bool {
        let orig = title.originalLanguages
        if let l = language { return r.languages.contains(l) || (orig.contains(l) && (r.languages.isEmpty || r.isMulti)) }
        if r.isDubbed { return false }
        if r.languages.isEmpty || r.isMulti { return true }
        return orig.isEmpty ? r.languages == ["eng"] || r.languages.count > 1 : !r.languages.isDisjoint(with: orig)
    }

    var isRecentMovie: Bool { !title.isSeries && (title.released.map { now.timeIntervalSince($0) < 120 * 86400 } ?? (title.year.map { $0 >= Calendar.current.component(.year, from: now) } ?? false)) }

    /// Sotto questo bitrate è un falso, oppure un 1080p così compresso da vedersi male.
    func sizeOK(_ r: Release, episodes: Int) -> Bool {
        let minutes = Double(title.runtime ?? (title.isSeries ? 30 : 90)) * Double(max(1, episodes))
        let perMinute: Double = r.resolution >= 2160 ? 35_000_000 : 14_000_000
        return Double(r.size) >= perMinute * minutes
    }

    func acceptable(_ r: Release, episodes: Int = 1) -> Bool {
        !r.isCam && !r.isUnplayable && r.resolution >= 1080 && languageOK(r) && sizeOK(r, episodes: episodes)
            && !(isRecentMovie && r.source <= .hdtv)
    }

    // MARK: Ordinamento

    func rank(_ r: Release) -> [Double] {
        switch mode {
        case .quality: return [Double(r.resolution), Double(r.source.rawValue), r.hdr ? 1 : 0, Double(min(r.seeds, 200)), Double(r.size)]
        case .speed: return [-seconds(r)]
        }
    }
    /// Tempo relativo: oltre 150 seed la banda di casa conta più dello sciame.
    func seconds(_ r: Release) -> Double { Double(r.size) / Double(max(1, min(r.seeds, 150))) }
    func best(_ rs: [Release], seeds: Int) -> Release? {
        rs.filter { $0.seeds >= seeds && (maxSize == nil || $0.size <= maxSize!) }.max { rank($0).lexicographicallyPrecedes(rank($1)) }
    }

    // MARK: Film

    public func pickMovie(_ all: [Release]) -> Outcome {
        let mine = all.filter(matches)
        let good = mine.filter { acceptable($0) }
        let cams = mine.filter(\.isCam)
        // Al cinema da poco e un solo rilascio "buono" in mezzo ai cam: quasi sempre è un falso.
        if isRecentMovie, !cams.isEmpty, good.filter({ $0.seeds >= mode.minSeeds }).count < 2 { return .onlyCam }
        if let b = best(good, seeds: mode.minSeeds) { return .found(Plan([b])) }
        if let b = best(good, seeds: 1) { return .fewSeeds(Plan([b])) }
        return cams.isEmpty ? .nothing : .onlyCam
    }

    // MARK: Serie

    public func pickEpisodes(_ all: [Release], season: Int, _ wanted: [Int]) -> Outcome {
        combine(episodes(all, season, wanted, seeds: mode.minSeeds), or: { episodes(all, season, wanted, seeds: 1) })
    }

    public func pickSeason(_ all: [Release], _ s: Int) -> Outcome {
        let aired = title.episodes[s] ?? []
        func plan(_ seeds: Int) -> Plan? {
            let p = pack(all, s...s, seeds: seeds)
            let e = aired.isEmpty ? nil : episodes(all, s, aired, seeds: seeds)
            guard let p else { return e }
            // Gli episodi singoli vincono solo se la stagione è intera e sono davvero migliori.
            guard let e, e.notes.isEmpty else { return Plan([p]) }
            let better: Bool
            if mode == .quality {
                let w = e.releases.min { rank($0).prefix(2).lexicographicallyPrecedes(rank($1).prefix(2)) }!
                better = rank(p).prefix(2).lexicographicallyPrecedes(rank(w).prefix(2))
            } else { better = e.releases.reduce(0) { $0 + seconds($1) } < seconds(p) * 0.7 }
            return better ? Plan(e.releases, notes: ["Episodi singoli: \(mode == .quality ? "qualità più alta" : "più veloci") del pacchetto"]) : Plan([p])
        }
        return combine(plan(mode.minSeeds), or: { plan(1) })
    }

    public func pickSeasons(_ all: [Release], _ seasons: [Int]) -> Outcome {
        if seasons.count == 1 { return pickSeason(all, seasons[0]) }
        guard let lo = seasons.min(), let hi = seasons.max() else { return .nothing }
        let whole = Array(lo...hi) == seasons ? pack(all, lo...hi, seeds: mode.minSeeds) : nil
        var total = Plan([]), missing: [Int] = [], few = false
        for s in seasons {
            switch pickSeason(all, s) {
            case .found(let p): total.releases += p.releases; total.notes += p.notes
            case .fewSeeds(let p): few = true; total.releases += p.releases; total.notes += p.notes
            default: missing.append(s)
            }
        }
        if let w = whole {
            let singlesBetter = missing.isEmpty && !few && (mode == .quality
                ? rank(w).prefix(2).lexicographicallyPrecedes(rank(total.releases.min { rank($0).prefix(2).lexicographicallyPrecedes(rank($1).prefix(2)) }!).prefix(2))
                : total.releases.reduce(0) { $0 + seconds($1) } < seconds(w) * 0.7)
            if !singlesBetter { return .found(Plan([w])) }
        }
        if total.releases.isEmpty { return .nothing }
        if !missing.isEmpty { total.notes.append("Non trovate: stagioni " + missing.map(String.init).joined(separator: ", ")) }
        return few ? .fewSeeds(total) : .found(total)
    }

    func pack(_ all: [Release], _ span: ClosedRange<Int>, seeds: Int) -> Release? {
        let count = span.reduce(0) { $0 + (title.episodes[$1]?.count ?? 1) }
        let isAll = title.seasons.first == span.lowerBound && title.seasons.last == span.upperBound
        return best(all.filter { r in
            (r.content == .seasons(span) || (isAll && r.content == .wholeSeries)) && matches(r) && acceptable(r, episodes: count)
        }, seeds: seeds)
    }

    func episodes(_ all: [Release], _ season: Int, _ wanted: [Int], seeds: Int) -> Plan? {
        let pool = all.filter { r in
            if case .episodes(season, let e) = r.content { return matches(r) && acceptable(r, episodes: e.count) }
            return false
        }
        var out: [Release] = [], left = Set(wanted)
        for n in wanted where left.contains(n) {
            let c = pool.filter { r in if case .episodes(_, let e) = r.content { return e.contains(n) && Set(e).isSubset(of: left) }; return false }
            guard let b = best(c, seeds: seeds), case .episodes(_, let e) = b.content else { continue }
            out.append(b); left.subtract(e)
        }
        if out.isEmpty { return nil }
        return Plan(out, notes: left.isEmpty ? [] : ["Episodi non trovati: " + left.sorted().map(String.init).joined(separator: ", ")])
    }

    private func combine(_ a: Plan?, or b: () -> Plan?) -> Outcome {
        // Un risultato incompleto con molti seed non deve nascondere quello completo con pochi.
        if let a, a.notes.allSatisfy({ !$0.hasPrefix("Episodi non trovati") }) { return .found(a) }
        if let b = b(), a == nil || b.releases.count > a!.releases.count { return .fewSeeds(b) }
        return a.map { .found($0) } ?? .nothing
    }
}
