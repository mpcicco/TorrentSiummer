import Foundation

public struct Plan: Sendable {
    public var releases: [Release]
    public var notes: [String] = []
    /// Cosa si sa dei sottotitoli italiani, se sono stati chiesti.
    public var subsNote: String? = nil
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
    public let title: Title, mode: Mode, language: String?, subsIta: Bool
    public var maxSize: Int64?
    let now: Date
    let matcher: Matcher

    public init(title: Title, mode: Mode, language: String?, subsIta: Bool = false, maxSize: Int64? = nil, now: Date = Date()) {
        self.title = title; self.mode = mode; self.language = language; self.subsIta = subsIta; self.maxSize = maxSize; self.now = now
        matcher = Matcher(title)
    }

    // MARK: Filtri

    public func matches(_ r: Release) -> Bool { matcher.verdict(r) == .yes }

    func languageOK(_ r: Release) -> Bool {
        let orig = title.originalLanguages
        if let l = language { return r.languages.contains(l) || (orig.contains(l) && (r.languages.isEmpty || r.isMulti)) }
        if r.isDubbed && !r.isMulti { return false }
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

    /// Senza risoluzione nel nome: con un peso che un DVD non può avere è di sicuro in HD.
    func looksHD(_ r: Release, episodes: Int) -> Bool {
        guard r.resolution == 0, !r.name.lowercased().has(rx(#"dvd|\bdisc|\biso\b|bd ?(25|50|66)|\bavc\b.*\bblu"#)) else { return false }
        return Double(r.size) >= 110_000_000 * Double(title.runtime ?? (title.isSeries ? 45 : 120)) * Double(max(1, episodes))
    }

    func acceptable(_ r: Release, episodes: Int = 1) -> Bool {
        !r.isCam && !r.isUnplayable && (r.resolution >= 1080 || looksHD(r, episodes: episodes)) && languageOK(r) && sizeOK(r, episodes: episodes)
            && !(isRecentMovie && r.source <= .hdtv)
    }

    // MARK: Ordinamento

    /// Se sono stati chiesti, i sottotitoli italiani vengono prima di tutto il resto.
    func subs(_ r: Release) -> Double { subsIta ? Double(r.subsIta.rawValue) : 0 }
    func rank(_ r: Release) -> [Double] {
        switch mode {
        case .quality: return [subs(r), Double(r.resolution), Double(r.source.rawValue), r.hdr ? 1 : 0, Double(min(r.seeds, 200)), Double(r.size)]
        case .speed: return [subs(r), -seconds(r)]
        }
    }
    /// Tempo relativo: oltre 150 seed la banda di casa conta più dello sciame.
    func seconds(_ r: Release) -> Double { Double(r.size) / Double(max(1, min(r.seeds, 150))) }
    func best(_ rs: [Release], seeds: Int) -> Release? {
        rs.filter { $0.seeds >= seeds && (maxSize == nil || $0.size <= maxSize!) }.max { rank($0).lexicographicallyPrecedes(rank($1)) }
    }

    private func faster(_ many: [Release], than one: Release) -> Bool {
        let s = many.map(subs).min() ?? 0
        return s != subs(one) ? s > subs(one) : many.reduce(0) { $0 + seconds($1) } < seconds(one) * 0.7
    }

    /// Aggiunge al risultato cosa aspettarsi dai sottotitoli.
    func describeSubs(_ o: Outcome) -> Outcome {
        guard subsIta else { return o }
        func add(_ p: Plan) -> Plan {
            var p = p
            switch p.releases.map(\.subsIta).min() {
            case .declared: p.subsNote = "Con sottotitoli in italiano"
            case .multi: p.subsNote = "Sottotitoli in più lingue: l'italiano è probabile, non garantito"
            default: p.subsNote = p.releases.contains { $0.subsIta != .unknown } ? "Sottotitoli in italiano non garantiti in tutti i torrent" : "Sottotitoli in italiano non garantiti: il torrent non li indica"
            }
            return p
        }
        switch o { case .found(let p): return .found(add(p)); case .fewSeeds(let p): return .fewSeeds(add(p)); default: return o }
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
                let w = e.releases.min { rank($0).prefix(3).lexicographicallyPrecedes(rank($1).prefix(3)) }!
                better = rank(p).prefix(3).lexicographicallyPrecedes(rank(w).prefix(3))
            } else { better = faster(e.releases, than: p) }
            return better ? Plan(e.releases, notes: ["Episodi singoli: \(e.releases.map(subs).min()! > subs(p) ? "sottotitoli migliori" : mode == .quality ? "qualità più alta" : "più veloci") del pacchetto"]) : Plan([p])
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
                ? rank(w).prefix(3).lexicographicallyPrecedes(rank(total.releases.min { rank($0).prefix(3).lexicographicallyPrecedes(rank($1).prefix(3)) }!).prefix(3))
                : faster(total.releases, than: w))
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
