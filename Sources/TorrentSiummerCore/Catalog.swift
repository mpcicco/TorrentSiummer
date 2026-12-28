import Foundation

/// Un film o una serie riconosciuti dal catalogo (Cinemeta, pubblico e senza chiave).
public struct Title: Codable, Equatable, Identifiable, Sendable {
    public var id: String, name: String, isSeries: Bool, year: Int?, poster: String?
    public var typed: String? = nil        // come l'ha scritto l'utente, es. titolo italiano
    public var country: String? = nil, released: Date? = nil, runtime: Int? = nil
    public var episodes: [Int: [Int]] = [:] // stagione → episodi già usciti
    public init(id: String, name: String, isSeries: Bool, year: Int?, poster: String? = nil) {
        self.id = id; self.name = name; self.isSeries = isSeries; self.year = year; self.poster = poster
    }
    public var seasons: [Int] { episodes.keys.filter { $0 > 0 }.sorted() }

    /// Lingue parlate plausibili in base al Paese; vuoto = sconosciute.
    public var originalLanguages: Set<String> {
        let map = ["united states": "eng", "united kingdom": "eng", "australia": "eng", "canada": "eng", "ireland": "eng", "new zealand": "eng",
                   "italy": "ita", "france": "fra", "belgium": "fra", "spain": "spa", "mexico": "spa", "argentina": "spa", "germany": "ger", "austria": "ger",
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
            async let s = search(text, series: true)
            if q.wanted != .unspecified { return try await s }
            async let m = search(text, series: false)
            let (ms, ss) = (try await m, try await s)
            // Film e serie omonimi: davanti il più popolare.
            let want = titleTokens(text)
            if let a = ms.first, let b = ss.first, titleTokens(a.name) == want, titleTokens(b.name) == want {
                async let pa = popularity(a), pb = popularity(b)
                if await pb > pa { let r = merge(text, ms, ss); return [b] + r.filter { $0.id != b.id } }
            }
            return merge(text, ms, ss)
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

    private static func popularity(_ t: Title) async -> Double {
        let m = (try? await json("/meta/\(t.isSeries ? "series" : "movie")/\(t.id).json"))?["meta"] as? [String: Any]
        return ((m?["popularities"] as? [String: Any])?["moviedb"] as? NSNumber)?.doubleValue ?? 0
    }

    static func merge(_ text: String, _ m: [Title], _ s: [Title]) -> [Title] {
        let want = titleTokens(text)
        let ranked = (m.enumerated().map { ($0.offset * 2, $0.element) } + s.enumerated().map { ($0.offset * 2 + 1, $0.element) })
        func score(_ x: (Int, Title)) -> Int { x.0 + (titleTokens(x.1.name) == want ? 0 : titleTokens(x.1.name).starts(with: want) ? 20 : 40) }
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
            var e: [Int: Set<Int>] = [:]
            for v in m["videos"] as? [[String: Any]] ?? [] {
                guard let s = v["season"] as? Int, let n = (v["episode"] ?? v["number"]) as? Int, let d = date(v["released"] ?? v["firstAired"]), d < Date() else { continue }
                e[s, default: []].insert(n)
            }
            t.episodes = e.mapValues { $0.sorted() }
        }
        return t
    }
}
