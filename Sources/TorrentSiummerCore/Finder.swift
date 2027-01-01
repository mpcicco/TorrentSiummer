import Foundation

public struct Request: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var title: Title, wanted: Wanted, mode: Mode, language: String?
    public var subsIta: Bool?   // facoltativo: gli avvisi già salvati non lo hanno
    public init(title: Title, wanted: Wanted, mode: Mode, language: String?, subsIta: Bool = false) { self.title = title; self.wanted = wanted; self.mode = mode; self.language = language; self.subsIta = subsIta }
    public var label: String {
        switch wanted {
        case .unspecified: return title.shown + (title.isSeries ? "" : title.year.map { " (\($0))" } ?? "")
        case .allSeasons: return "\(title.shown), tutte le stagioni"
        case .seasons(let s): return "\(title.shown), stagion\(s.count == 1 ? "e" : "i") " + s.map(String.init).joined(separator: ", ")
        case .episodes(let s, let e): return "\(title.shown) \(s)×" + e.map(String.init).joined(separator: ", ")
        }
    }
}

public enum FinderError: LocalizedError {
    case offline, notReady
    public var errorDescription: String? {
        self == .offline ? "Nessuna fonte ha risposto. Controlla la connessione e riprova."
            : "Manca qualcosa per cercare. Apri “Configurazione” dall'icona di TorrentSiummer nella barra dei menu."
    }
}

public enum Finder {
    /// Le release trovate restano disponibili per ricalcolare la scelta (es. se manca spazio) senza cercare di nuovo.
    public struct Found: Sendable { public var request: Request; public var releases: [Release]
        private var picker: Picker { Picker(title: request.title, mode: request.mode, language: request.language, subsIta: request.subsIta == true) }
        private func choose(_ p: Picker, _ rs: [Release]) -> Outcome {
            switch request.wanted {
            case .unspecified where !request.title.isSeries: return p.describeSubs(p.pickMovie(rs))
            case .unspecified, .allSeasons: return p.describeSubs(p.pickSeasons(rs, request.title.seasons))
            case .seasons(let s): return p.describeSubs(p.pickSeasons(rs, s))
            case .episodes(let s, let e): return p.describeSubs(p.pickEpisodes(rs, season: s, e))
            }
        }
        public func outcome() -> Outcome { choose(picker, releases) }
        /// Al posto di `p`, che non ci sta: la migliore che entra in `budget` secondo la modalità scelta.
        public func bestFitting(_ budget: Int64, insteadOf p: Plan) -> Plan? {
            picker.bestFitting(releases, budget: budget, missing: p.missing, choose: choose)
        }
    }

    public static func find(_ request: Request) async throws -> Found {
        guard Setup.check().ready else { throw FinderError.notReady }
        var req = request
        req.title = (try? await Catalog.details(request.title)) ?? request.title
        let t = req.title
        let base = titleTokens(t.name).joined(separator: " ")
        var names = [base]
        for n in [t.local, t.typed].compactMap({ $0 }).map({ titleTokens($0).joined(separator: " ") }) where !n.isEmpty && !names.contains(where: { $0.hasPrefix(n) }) { names.append(n) }
        let lang = req.language == "ita" ? " ita" : ""
        let subs = req.subsIta == true
        func two(_ n: Int) -> String { String(format: "%02d", n) }

        var queries: [String] = []
        var seasons: [Int] = []
        for n in names {
            switch req.wanted {
            case .unspecified where !t.isSeries:
                let y = t.year.map { " \($0)" } ?? ""
                queries += [n + y, n + y + " 2160p"]
                if !lang.isEmpty || subs { queries.append(n + " ita") }
            case .episodes(let s, let e): queries += e.map { "\(n) s\(two(s))e\(two($0))" + lang }
            case .seasons(let s): seasons = s; queries += s.flatMap { ["\(n) s\(two($0))" + lang, "\(n) season \($0)"] }
            case .allSeasons, .unspecified: seasons = t.seasons; queries += [n + " complete"] + t.seasons.map { "\(n) s\(two($0))" + lang }
            }
        }
        // I sottotitoli italiani si trovano di solito nelle versioni con "ita" nel nome.
        if subs, lang.isEmpty, t.isSeries { queries += queries.filter { $0.has(rx(#"s\d\d(e\d\d)?$"#)) }.map { $0 + " ita" } }
        if seasons.count > 1 { queries.append(base) }
        let r = await Engines.shared.search(queries)
        guard !r.answered.isEmpty else { throw FinderError.offline }
        req.title = await Catalog.clarify(t, r.releases)
        var found = Found(request: req, releases: r.releases)

        // Episodi singoli solo dove possono battere il pacchetto: evita decine di ricerche inutili.
        let p = Picker(title: req.title, mode: req.mode, language: req.language, subsIta: subs)
        var extra: [String] = []
        for s in seasons {
            if let b = p.pack(r.releases, s...s, seeds: req.mode.minSeeds),
               !subs || b.subsIta == .declared,
               req.mode == .quality ? (b.resolution >= 2160 && b.source >= .webdl && p.score(b) >= 0.75) : b.seeds >= 100 { continue }
            extra += (t.episodes[s] ?? []).map { "\(base) s\(two(s))e\(two($0))" + lang }
        }
        if !extra.isEmpty, extra.count <= 60 { found.releases += await Engines.shared.search(extra, only: r.answered).releases }
        return found
    }
}
