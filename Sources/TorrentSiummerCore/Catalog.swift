import Foundation

/// Un film o una serie riconosciuti dal catalogo (Cinemeta, pubblico e senza chiave).
public struct Title: Codable, Equatable, Identifiable, Sendable {
    public var id: String, name: String, isSeries: Bool, year: Int?, poster: String?
    public var typed: String? = nil        // come l'ha scritto l'utente, es. titolo italiano
    public var local: String? = nil        // titolo nella lingua dell'audio, solo se diverso da `name`: vedi `LocalNames`
    public var country: String? = nil, released: Date? = nil, runtime: Int? = nil
    public var episodes: [Int: [Int]] = [:] // stagione → episodi già usciti
    // Ricavati dal catalogo guardando i torrent trovati, vedi `Catalog.clarify`. Facoltativi: gli avvisi già salvati non li hanno.
    public var aliases: [String]? = nil      // altri nomi con cui i torrent chiamano quest'opera
    public var strangers: [String]? = nil    // nomi simili che sono altre opere
    public var seasonYears: [Int: Int]? = nil // stagione → anno di uscita
    public var rivals: [Int]? = nil          // anni delle opere omonime
    public init(id: String, name: String, isSeries: Bool, year: Int?, poster: String? = nil) {
        self.id = id; self.name = name; self.isSeries = isSeries; self.year = year; self.poster = poster
    }
    /// Il nome da mostrare: quello nella lingua dell'audio, se si conosce.
    public var shown: String { local ?? name }
    public mutating func setLocal(_ n: String?) { local = n.flatMap { titleTokens($0).isEmpty || titleTokens($0) == titleTokens(name) ? nil : $0 } }
    public var seasons: [Int] { episodes.keys.filter { $0 > 0 }.sorted() }

    /// Lingue parlate plausibili in base al Paese; vuoto = sconosciute.
    public var originalLanguages: Set<String> {
        let map = ["united states": "eng", "united kingdom": "eng", "australia": "eng", "canada": "eng", "ireland": "eng", "new zealand": "eng",
                   "west germany": "ger", "east germany": "ger", "soviet union": "rus", "czechoslovakia": "cze", "italy": "ita", "france": "fra", "belgium": "fra", "spain": "spa", "mexico": "spa", "argentina": "spa", "germany": "ger", "austria": "ger",
                   "japan": "jpn", "south korea": "kor", "korea": "kor", "china": "chi", "hong kong": "chi", "taiwan": "chi", "india": "hin", "brazil": "por", "portugal": "por",
                   "russia": "rus", "poland": "pol", "turkey": "tur", "netherlands": "dut", "sweden": "swe", "denmark": "dan", "norway": "nor", "ukraine": "ukr", "czech republic": "cze"]
        return Set((country ?? "").lowercased().split(separator: ",").compactMap { map[$0.trimmingCharacters(in: .whitespaces)] })
    }
}

public enum Catalog {
    static let base = "https://v3-cinemeta.strem.io"
    static let session: URLSession = { let c = URLSessionConfiguration.default; c.timeoutIntervalForRequest = 10; return URLSession(configuration: c) }()

    private static func json(_ path: String) async throws -> [String: Any] {
        let (d, _) = try await session.data(from: URL(string: base + path)!)
        return (try JSONSerialization.jsonObject(with: d) as? [String: Any]) ?? [:]
    }

    private static func search(_ text: String, series: Bool) async throws -> [Title] {
        let q = text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        let metas = try await json("/catalog/\(series ? "series" : "movie")/top/search=\(q).json")["metas"] as? [[String: Any]] ?? []
        return metas.compactMap { m in
            guard let id = m["id"] as? String, let name = m["name"] as? String else { return nil }
            var t = Title(id: id, name: name, isSeries: series, year: (m["releaseInfo"] as? String).flatMap { Int($0.prefix(4)) }, poster: m["poster"] as? String)
            t.typed = text
            return t
        }
    }

    public static func search(_ q: Query) async throws -> [Title] {
        guard !q.title.isEmpty else { return [] }
        func both(_ text: String) async throws -> [Title] {
            if q.wanted != .unspecified { let r = try await search(text, series: true); return await famous(text, r, [], merge(text, [], r)) }
            async let s = search(text, series: true), m = search(text, series: false)
            let (ms, ss) = (try await m, try await s)
            return await famous(text, ms, ss, merge(text, ms, ss))
        }
        // "nosferatu 1922": se il titolo intero non esiste, il numero finale è l'anno.
        if let y = q.title.groups(rx(#"^(.+?) \(?((?:19|20)\d\d)\)?$"#)).first {
            let full = try await both(q.title)
            if full.first.map({ titleTokens($0.name) == titleTokens(q.title) }) == true { return full }
            let year = Int(y[2]!)!
            let r = try await both(y[1]!)
            let hit = r.filter { $0.year == year }
            return hit.isEmpty ? full + r : hit
        }
        return try await both(q.title)
    }

    /// Mette davanti l'opera più nota tra quelle che si chiamano così, o la cui traduzione è quella scritta:
    /// "la grande bellezza" è The Great Beauty, non una serie sconosciuta con lo stesso nome.
    private static func famous(_ text: String, _ a: [Title], _ b: [Title], _ ranked: [Title]) async -> [Title] {
        let want = titleTokens(text).map(Matcher.plain), words = Set(want).subtracting(Matcher.articles)
        func exact(_ t: Title) -> Bool { titleTokens(t.name).map(Matcher.plain) == want }
        // Nessuna parola in comune: il catalogo l'ha trovata per il titolo in un'altra lingua.
        func translated(_ t: Title) -> Bool { words.isDisjoint(with: titleTokens(t.name).map(Matcher.plain)) }
        guard let first = ranked.first else { return ranked }
        // Se un elenco contiene il nome esatto ma davanti ha una traduzione, il titolo cercato è di quel tipo.
        let home = [a, b].filter { l in l.first.map(translated) == true && l.contains(where: exact) }
        var rivals = (home.isEmpty ? [a, b] : home).compactMap(\.first).filter { exact($0) || translated($0) }
        rivals.removeAll { $0.id == first.id }
        guard !rivals.isEmpty else { return ranked }
        let fame = await withTaskGroup(of: (String, Double).self) { g in
            for t in rivals + [first] { g.addTask { (t.id, await popularity(t)) } }
            return await g.reduce(into: [String: Double]()) { $0[$1.0] = $1.1 }
        }
        let mine = fame[first.id] ?? 0
        guard let top = rivals.max(by: { fame[$0.id]! < fame[$1.id]! }), fame[top.id]! > mine * (exact(top) ? 1 : exact(first) ? 3 : 30) else { return ranked }
        return [top] + ranked.filter { $0.id != top.id }
    }

    private static func popularity(_ t: Title) async -> Double {
        let m = (try? await json("/meta/\(t.isSeries ? "series" : "movie")/\(t.id).json"))?["meta"] as? [String: Any]
        return ((m?["popularities"] as? [String: Any])?["moviedb"] as? NSNumber)?.doubleValue ?? 0
    }

    /// Per i nomi dubbi chiede al catalogo di quale opera parlano, così sottotitoli e titoli tradotti non si perdono e gli omonimi restano fuori.
    static func clarify(_ title: Title, _ releases: [Release], limit: Int = 40) async -> Title {
        var t = title
        let same = titleTokens(title.name)
        let twins = try? await search(title.name, series: title.isSeries)
        t.rivals = twins.map { $0.filter { $0.id != title.id && titleTokens($0.name) == same }.compactMap(\.year) }
        let m = Matcher(t)
        var doubts: [String: (weight: Double, year: Int?, pieces: [String], starts: Bool)] = [:]
        for r in releases where r.resolution >= 1080 && m.verdict(r) == .unsure {
            let p = m.parts(r.name), w = m.overlap(r)
            if w > 0, w > (doubts[p.key]?.weight ?? 0) { doubts[p.key] = (w, p.years.first, p.segments.count > 1 ? p.segments.filter { $0.count > 1 }.map(Matcher.key) : [], m.startsWithTitle(p)) }
        }
        let ask = doubts.sorted { ($0.value.weight, $1.key) > ($1.value.weight, $0.key) }.prefix(limit)
        await withTaskGroup(of: (String, Bool?).self) { g in
            for (k, v) in ask { g.addTask {
                // Prima il nome intero, poi (per i film) i pezzi: spesso uno è il titolo tradotto.
                for q in [k] + (title.isSeries ? [] : v.pieces.prefix(3)) {
                    guard let found = try? await search(q, series: title.isSeries) else { return (k, nil) }
                    // Tra i risultati conta il primo dell'anno giusto; un'opera che si chiama proprio così vince su tutto.
                    let key = titleTokens(q)
                    // "The Matrix Reloaded (1999)": l'anno è sbagliato, ma il nome è di un'altra opera.
                    if q == k, !found.contains(where: { $0.id == title.id && titleTokens($0.name) == key }), found.contains(where: { titleTokens($0.name) == key }) { return (k, false) }
                    let pool = title.isSeries ? found : found.filter { f in v.year == nil || f.year.map { abs($0 - v.year!) <= 1 } == true }
                    if let hit = pool.first(where: { titleTokens($0.name) == key }) ?? pool.first { return (k, hit.id == title.id) }
                }
                return (k, v.starts)
            } }
            for await (k, ok) in g {
                if ok == true { t.aliases = (t.aliases ?? []) + [k] } else if ok == false { t.strangers = (t.strangers ?? []) + [k] }
            }
        }
        return t
    }

    static func merge(_ text: String, _ m: [Title], _ s: [Title]) -> [Title] {
        // "se7en" e "Seven" sono lo stesso nome.
        func words(_ x: String) -> [String] { titleTokens(x).map(Matcher.plain) }
        let want = words(text)
        let ranked = (m.enumerated().map { ($0.offset * 2, $0.element) } + s.enumerated().map { ($0.offset * 2 + 1, $0.element) })
        func score(_ x: (Int, Title)) -> Int { x.0 + (words(x.1.name) == want ? 0 : words(x.1.name).starts(with: want) ? 20 : 40) }
        return ranked.sorted { score($0) < score($1) }.map(\.1)
    }

    public static func details(_ t: Title) async throws -> Title {
        guard let m = try await json("/meta/\(t.isSeries ? "series" : "movie")/\(t.id).json")["meta"] as? [String: Any] else { return t }
        var t = t
        let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func date(_ v: Any?) -> Date? { (v as? String).flatMap { iso.date(from: $0) } }
        t.country = m["country"] as? String
        t.released = date(m["released"])
        t.runtime = (m["runtime"] as? String)?.groups(rx(#"(?:(\d+) ?h)? ?(?:(\d+) ?m)?"#)).first
            .map { (Int($0[1] ?? "") ?? 0) * 60 + (Int($0[2] ?? "") ?? 0) }.flatMap { $0 > 0 ? $0 : nil }
        if t.isSeries {
            var e: [Int: Set<Int>] = [:], years: [Int: Int] = [:]
            for v in m["videos"] as? [[String: Any]] ?? [] {
                guard let s = v["season"] as? Int, let n = (v["episode"] ?? v["number"]) as? Int, let d = date(v["released"] ?? v["firstAired"]), d < Date() else { continue }
                e[s, default: []].insert(n)
                years[s] = min(years[s] ?? .max, Calendar(identifier: .gregorian).component(.year, from: d))
            }
            t.episodes = e.mapValues { $0.sorted() }; t.seasonYears = years
        }
        return t
    }
}
