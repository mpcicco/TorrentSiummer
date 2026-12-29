import Foundation

/// Come si chiama un'opera nelle lingue che riconosciamo, secondo Wikidata.
public struct LocalNames: Equatable, Sendable {
    public var labels: [String: String] = [:]    // lingua → titolo
    public var original: Set<String> = []        // lingue originali
    public init() {}

    static let codes = ["it": "ita", "en": "eng", "fr": "fra", "es": "spa", "de": "ger"]
    /// Parole tipiche: senza, un titolo "spagnolo" può essere quello giapponese traslitterato ("Kimi no Na wa").
    private static let typical: [String: Set<String>] = [
        "fra": ["le", "la", "les", "un", "une", "de", "des", "du", "et", "au", "aux", "en", "dans", "pour", "sur"],
        "spa": ["el", "la", "los", "las", "un", "una", "de", "del", "y", "en", "al", "para", "por", "con"],
        "ger": ["der", "die", "das", "den", "dem", "des", "ein", "eine", "und", "im", "von", "zu", "ist", "mit"],
    ]

    /// In che lingua è scritto il titolo; nil se è quello internazionale o non si può dire.
    func language(of typed: String, name: String) -> String? {
        let t = titleTokens(typed)
        /// L'ultima parola può essere ancora a metà.
        func inside(_ words: [String], _ other: String) -> Bool {
            let o = titleTokens(other)
            return words.enumerated().allSatisfy { i, w in o.contains(w) || (i == words.count - 1 && o.contains { $0.hasPrefix(w) }) }
        }
        let words = t.filter { !Matcher.articles.contains($0) }
        guard !words.isEmpty, !([name] + [labels["eng"]].compactMap { $0 }).contains(where: { inside(words, $0) }) else { return nil }
        let fits = labels.filter { l, n in
            l != "eng" && inside(t, n) && (l == "ita" || original.contains(l) || !Self.typical[l, default: []].isDisjoint(with: titleTokens(n)))
        }
        let full = Set(fits.filter { titleTokens($0.value) == t }.keys), any = full.isEmpty ? Set(fits.keys) : full
        if full.isEmpty, any.contains("ita") { return "ita" }
        // Lo stesso titolo in più lingue è di solito quello originale: "La casa de papel" si chiama così anche in Francia.
        return any.intersection(original).sorted().first ?? (any.count == 1 ? any.first : nil)
    }
}

extension Query {
    /// La lingua dell'audio per quest'opera: quella chiesta o, se non è chiesta, quella in cui è scritto il titolo.
    public func audio(for t: Title, _ n: LocalNames?) -> String? {
        if language != nil || original || subsIta || subsEng { return language }
        return n?.language(of: t.typed ?? title, name: t.name)
    }
    /// L'opera con il titolo nella lingua dell'audio.
    public func localized(_ t: Title, _ n: LocalNames?) -> Title {
        var t = t
        let l = audio(for: t, n)
        t.setLocal(l == "eng" ? nil : l.flatMap { n?.labels[$0] })
        return t
    }
}

extension Catalog {
    /// Titoli nelle varie lingue da Wikidata, a partire dai codici IMDb (il catalogo ha solo quelli internazionali).
    /// Chi manca non è su Wikidata; se non risponde lancia un errore.
    public static func localNames(_ ids: [String]) async throws -> [String: LocalNames] {
        let ok = ids.filter { $0.has(rx(#"^tt\d+$"#)) }
        guard !ok.isEmpty else { return [:] }
        let langs = LocalNames.codes.keys.sorted().map { "\"\($0)\"" }.joined(separator: ", ")
        let sparql = "SELECT DISTINCT ?id ?g ?l WHERE { VALUES ?id { \(ok.map { "\"\($0)\"" }.joined(separator: " ")) } ?f wdt:P345 ?id. { ?f rdfs:label ?l. FILTER(lang(?l) IN (\(langs))) BIND(lang(?l) AS ?g) } UNION { ?f wdt:P364 ?o. ?o wdt:P218 ?l. BIND(\"original\" AS ?g) } }"
        var r = URLRequest(url: URL(string: "https://query.wikidata.org/sparql?query=" + (sparql.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""))!, timeoutInterval: 5)
        r.setValue("application/sparql-results+json", forHTTPHeaderField: "Accept")
        let (d, resp) = try await session.data(for: r)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try localNames(from: d)
    }

    static func localNames(from data: Data) throws -> [String: LocalNames] {
        struct Reply: Decodable { struct Value: Decodable { let value: String }; struct Results: Decodable { let bindings: [[String: Value]] }; let results: Results }
        return try JSONDecoder().decode(Reply.self, from: data).results.bindings.reduce(into: [:]) { out, b in
            guard let id = b["id"]?.value, let g = b["g"]?.value, let v = b["l"]?.value else { return }
            if g == "original" { if let c = LocalNames.codes[v] { out[id, default: .init()].original.insert(c) }; return }
            // "Titolo (film 2006)": la parentesi serve a Wikidata per distinguere gli omonimi.
            let l = v.removing(rx(#"\s*\((?:film|serie|miniserie)[^)]*\)$"#), with: "")
            guard let c = LocalNames.codes[g], !l.isEmpty else { return }
            out[id, default: .init()].labels[c] = out[id]?.labels[c].map { min($0, l) } ?? l
        }
    }
}
