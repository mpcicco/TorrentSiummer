import Foundation

/// Decide se il nome di un torrent parla del titolo cercato. Nessun accesso alla rete: quello che serve dal catalogo arriva già dentro `Title`.
struct Matcher: Sendable {
    enum Verdict: Equatable { case yes, no, unsure }   // unsure = lo può dire il catalogo

    let title: Title
    private let names: [Name]
    private let aliases: Set<String>
    private let foreign: Set<String>
    private let rivals: [Int]

    struct Name: Sendable {
        let tokens: [String], joined: String, loose: String, digits: String
        init(_ t: [String]) {
            tokens = Matcher.merged(t).map(Matcher.plain); joined = tokens.joined()
            loose = tokens.filter { !Matcher.articles.contains($0) }.joined()
            digits = joined.filter(\.isNumber)
        }
    }

    init(_ title: Title) {
        self.title = title
        var n = [titleTokens(title.name)]
        // Il titolo tradotto e il testo digitato valgono come titoli alternativi, ma non se sono solo un pezzo di un altro nome.
        for t in [title.local, title.typed].compactMap({ $0 }).map(titleTokens) where !t.isEmpty && !n.contains(where: { $0.starts(with: t) }) { n.append(t) }
        // "Dead Reckoning Part One" gira anche senza "Part One".
        for x in n where Self.core(x).count >= 2 && Self.core(x) != x { n.append(Self.core(x)) }
        names = n.filter { !$0.isEmpty }.map(Name.init)
        aliases = Set(title.aliases ?? []); foreign = Set(title.strangers ?? []); rivals = title.rivals ?? []
    }

    /// "Se7en" → "seven": cifre usate come lettere dentro una parola.
    static func plain(_ w: String) -> String {
        guard let a = w.first, let b = w.last, a.isLetter, b.isLetter, w.contains(where: \.isNumber) else { return w }
        let map: [Character: Character] = ["0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "v"]
        return String(w.map { map[$0] ?? $0 })
    }

    // MARK: Vocabolario

    static let articles: Set<String> = ["the", "a", "an", "and", "of", "il", "la", "le", "lo", "gli", "i", "l"]
    /// Parole che descrivono l'edizione, non un'altra opera.
    static let edition: Set<String> = ["dc", "director", "directors", "cut", "extended", "ext", "remastered", "remaster", "rem", "restored", "theatrical", "unrated", "uncut", "uncensored", "open", "matte", "imax", "special", "edition", "edizione", "speciale", "estesa", "versione", "version", "final", "ultimate", "definitive", "criterion", "collectors", "limited", "anniversary", "remux", "proper", "repack", "hybrid", "regraded", "fullscreen", "widescreen", "movie", "film", "v2", "v3", "v4", "hd", "fhd", "fullhd", "uhd", "hdr", "dv", "multi", "dual", "audio", "dublado", "dubbed", "ita", "eng", "complete", "completa", "integrale", "series", "serie", "miniseries", "mini", "tv", "rated", "colorized", "tinted", "redux", "despecialized", "noir", "enhanced", "edt", "ed", "international", "bd", "bdrip"]
    /// Parole che indicano una raccolta o un contenuto che parla dell'opera, non l'opera.
    static let other: Set<String> = ["anthology", "antology", "collection", "trilogy", "trilogia", "trilogie", "quadrilogy", "quadrilogia", "tetralogy", "pentalogy", "saga", "duology", "dilogy", "rifftrax", "trailer", "soundtrack", "ost", "making", "featurette", "featurettes", "reacts", "commentary", "audiobook", "bonus", "extras", "parody", "xxx", "porn"]

    // MARK: Pulizia

    private static let site = rx(#"^\s*(?:\[?\s*(?:www\.)?[a-z0-9\-]+\.(?:org|com|net|to|nz|mx|re|cc|io|info|eu|me|tv|se|ws|pw|si|sx|biz|xyz|club|site|online|la|li)\s*\]?[\s\-_:]+)+"#)
    private static let junk = rx(#"\[(?:www\.[^\]]*|[^\]]*(?:字幕|双语)[^\]]*)\]"#)
    private static let extensionEnd = rx(#"\.(mkv|mp4|avi|m4v|webm|ts|m2ts|iso)$"#)
    private static let nonLatin = rx(#"[^\p{Latin}\p{N}\p{P}\p{S}\p{Z}\p{M}]+(?:\d*[^\p{Latin}\p{N}\p{P}\p{S}\p{Z}\p{M}]+)*\d*"#)
    private static let separators = rx(#"\s+[-–—|~]+\s*|\s*[-–—|~]+\s+|--+|_-_|\.-\.|[\[\](){}:;/|•【】]+|,\s|\baka\b|\ba\.k\.a\.?"#)
    private static let frame = rx(#"\b(?:1920|3840) ?x ?\d{3,4}\b"#)
    private static let owner = rx(#"^\s*[\p{L}. ]{3,30}['’]s[\s.]+"#)

    /// Dove finisce il titolo e iniziano i dati tecnici.
    private static let technical = rx(#"\b(?:s\d{1,2}(?![a-z0-9])|s\d{1,2} ?[ex]p?\d+|\d{1,2}x\d{2,3}|(?:season|seasons|stagione|stagioni|temporada|saison|staffel|series)[ ._]*(?:\d{1,2}|one\b|two\b|three\b|four\b|five\b|six\b|seven\b|eight\b|nine\b|ten\b)|(?:complete[ ._]+)?(?:first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|\d{1,2}(?:st|nd|rd|th|a|ª))[ ._]+(?:season|stagione|temporada)|\d{1,2}[ ._]+(?:stagione|сезон)|(?:2160|1440|1080|720|576|540|480|360)[pi]|4k|uhd|full ?hd|fhd|blu-?ray|bd-?rip|br-?rip|bd-?remux|remux|web-?dl|web-?rip|web|hdtv|hdrip|dvd-?rip|dvd|hdcam|hd-?ts|hdts|camrip|telesync|x26[45]|h\.?26[45]|hevc|1920x\d+|3840x\d+|(?:19|20)\d\d[ ]*-[ ]*(?:(?:19|20)\d\d))\b"#)
    private static let yearRx = rx(#"(?<![\dx])((?:19|20)\d\d)(?![\dxp])"#)
    private static let span = rx(#"(?<!\d)(?:19|20)\d\d[ ._]*[-–,_][ ._]*(?:19|20)\d\d(?!\d)"#)

    /// "S.H.I.E.L.D." e "U.S." diventano una parola sola.
    static func merged(_ t: [String]) -> [String] {
        var out: [String] = [], run: [String] = []
        func flush() { if run.count > 1 { out.append(run.joined()) } else { out += run }; run = [] }
        for x in t { if x.count == 1, x.first!.isLetter { run.append(x) } else { flush(); out.append(x) } }
        flush(); return out
    }

    struct Parts { var segments: [[String]]; var after: [String]; var years: [Int]; var hasSpan: Bool; var hyphen: [String]?
        var all: [String] { segments.flatMap { $0 } }
        var key: String { Matcher.key(all) }
    }
    static func key(_ t: [String]) -> String { merged(t).joined(separator: " ") }

    func parts(_ raw: String) -> Parts {
        var s = raw.replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "\\'", with: "'")
        s = s.removing(Self.extensionEnd, with: "").removing(Self.site, with: "").removing(Self.junk).removing(Self.nonLatin, with: " | ")
        s = s.replacingOccurrences(of: "_-_", with: " - ").replacingOccurrences(of: "_", with: " ").removing(Self.frame, with: " 1080p ")
        let ns = s as NSString
        let mine = title.year
        func years(_ r: NSRange) -> [(Int, NSRange)] { Self.yearRx.matches(in: s, range: r).map { (Int(ns.substring(with: $0.range(at: 1)))!, $0.range) } }
        let full = NSRange(location: 0, length: ns.length)
        // I numeri che fanno parte del nome ("1917", "2001: Odissea…") non sono l'anno di uscita.
        let inName = Set(names.flatMap { $0.tokens.compactMap { Int($0) }.filter { $0 > 1900 && $0 < 2100 } })
        let found = years(full)
        var release = found.filter { y in !inName.contains(y.0) || y.0 == mine && found.filter { $0.0 == y.0 }.count > 1 }
        if release.isEmpty, let mine, inName.contains(mine), let l = found.last(where: { $0.0 == mine }) { release = [l] }
        func blank(_ x: String) -> Bool { titleTokens(x).isEmpty }
        // Il titolo finisce al primo dato tecnico o all'anno, purché prima ci sia qualcosa.
        var start = 0
        if let f = release.first, blank(ns.substring(to: f.1.location)), !(inName.contains(f.0) && found.filter { $0.0 == f.0 }.count < 2) { start = f.1.location + f.1.length }
        var end = ns.length
        for m in Self.technical.matches(in: s, range: full) where m.range.location >= start && !blank(ns.substring(with: NSRange(location: start, length: m.range.location - start))) { end = m.range.location; break }
        let hardEnd = end
        for (i, y) in release.enumerated() where y.1.location >= start && y.1.location < end && !blank(ns.substring(with: NSRange(location: start, length: y.1.location - start))) {
            if inName.contains(y.0), i < release.count - 1 { continue }
            end = y.1.location; break
        }
        // "Fritz Lang's Metropolis": il possessivo iniziale è l'autore, a meno che faccia parte del nome.
        func author(_ x: String) -> String {
            let y = x.removing(Self.owner, with: "")
            return y == x || fit(titleTokens(x)) != .none || fit(Self.core(titleTokens(y))) == .none ? x : y
        }
        func segments(_ x: String) -> [[String]] { x.removing(Self.separators, with: "\u{1}").split(separator: "\u{1}").map { titleTokens(author(String($0))) }.filter { !$0.isEmpty } }
        let head = ns.substring(with: NSRange(location: start, length: max(0, end - start)))
        let tail = end < hardEnd ? ns.substring(with: NSRange(location: min(end + 4, hardEnd), length: max(0, hardEnd - end - 4))) : ""
        return Parts(segments: segments(head), after: segments(tail).first ?? [], years: release.map(\.0), hasSpan: s.has(Self.span),
                     hyphen: head.lastIndex(of: "-").map { titleTokens(String(head[head.index(after: $0)...])) })
    }

    // MARK: Confronto

    private enum Fit: Int { case none, typo, article, exact }

    private func fit(_ t: [String]) -> Fit {
        let c = Name(t)
        guard !c.joined.isEmpty else { return .none }
        // Nome ripetuto o i due nomi di fila: "1917 1917", "Money Heist La Casa de Papel".
        if t.count > 1, names.contains(where: { a in names.contains { a.joined + $0.joined == c.joined } }) { return .exact }
        var best = Fit.none
        for n in names {
            if c.joined == n.joined { return .exact }
            // Parti numerate diverse sono opere diverse: "Kill Bill 1" non è "Kill Bill 2".
            guard c.digits == n.digits else { continue }
            if c.loose == n.loose, c.loose.count >= 3 { best = .article }
            else if best == .none, Self.close(c.joined, n.joined) { best = .typo }
        }
        return best
    }

    /// Una lettera sbagliata nei titoli medi, due in quelli lunghi.
    static func close(_ a: String, _ b: String) -> Bool {
        let limit = min(a.count, b.count) >= 14 ? 2 : min(a.count, b.count) >= 7 ? 1 : 0
        guard limit > 0, abs(a.count - b.count) <= limit else { return false }
        let x = Array(a), y = Array(b)
        var before = [Int](), row = Array(0...y.count)
        for i in 1...x.count {
            var next = [i] + [Int](repeating: 0, count: y.count)
            for j in 1...y.count {
                next[j] = min(row[j] + 1, next[j - 1] + 1, row[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
                if i > 1, j > 1, x[i - 1] == y[j - 2], x[i - 2] == y[j - 1] { next[j] = min(next[j], before[j - 2] + 1) }
            }
            before = row; row = next
        }
        return row[y.count] <= limit
    }

    /// Toglie le parole di edizione in fondo, lasciando almeno una parola.
    private static func core(_ t: [String]) -> [String] {
        var t = t
        while t.count > 1 {
            if edition.contains(t.last!) { t.removeLast() }
            else if t.count > 2, t.last == "1", ["part", "chapter", "vol", "parte", "capitolo"].contains(t[t.count - 2]) { t.removeLast(2) }
            else { break }
        }
        return t
    }

    /// Quanto bene il titolo compare nei segmenti, e se intorno c'è altro testo.
    private func look(_ segs: [[String]]) -> (fit: Fit, last: Bool, alone: Bool) {
        var best = (fit: Fit.none, last: false, alone: false)
        for i in segs.indices { for j in i..<min(segs.count, i + 5) {
            let joined = segs[i...j].flatMap { $0 }
            let f = max(fit(joined).rawValue, fit(Self.core(joined)).rawValue)
            guard f > 0 else { continue }
            let after = segs[(j + 1)...].allSatisfy { $0.allSatisfy { Self.edition.contains($0) } || fit($0) != .none }
            let before = i == 0 || segs[..<i].allSatisfy { fit($0) != .none }
            let r = (fit: Fit(rawValue: f)!, last: after, alone: after && before)
            if r.alone && !best.alone || r.alone == best.alone && (r.last && !best.last || r.last == best.last && f > best.fit.rawValue) { best = r }
        } }
        // "2001 - Odissea nello spazio - A Space Odyssey": il nome è spezzato tra il primo e l'ultimo segmento.
        if best.fit == .none, segs.count > 2, fit(segs.first! + segs.last!) == .exact { best = (.exact, true, false) }
        return best
    }

    func verdict(_ r: Release) -> Verdict {
        let p = parts(r.name), all = p.all
        guard !all.isEmpty else { return .no }
        let own = Set(names.flatMap(\.tokens)), pack: Set<String> = title.isSeries ? ["extras", "bonus", "featurettes"] : []
        if all.contains(where: { Self.other.contains($0) && !own.contains($0) && !pack.contains($0) }) { return .no }
        return title.isSeries ? series(r, p) : movie(r, p)
    }

    private func movie(_ r: Release, _ p: Parts) -> Verdict {
        switch r.content { case .episodes, .seasons: return .no; default: break }
        if p.hasSpan { return .no }
        let mine = title.year
        let l = look(p.segments), second = fit(p.after)
        guard let mine, !p.years.isEmpty else {
            // Senza anno si accetta solo un titolo che nel catalogo è unico.
            return mine != nil && l.fit == .exact && l.alone && title.rivals != nil && rivals.isEmpty ? .yes : .no
        }
        let exactYear = p.years.contains(mine), near = p.years.contains { abs($0 - mine) <= 1 }
        guard near, exactYear || !p.years.contains(where: rivals.contains) else { return .no }
        if foreign.contains(p.key) { return .no }
        if aliases.contains(p.key) { return .yes }
        if l.fit == .exact, l.alone || exactYear, l.alone || names[0].joined.count > 4 || p.segments.first.map({ fit($0) != .none }) == true { return .yes }
        // Un nome di una sola parola corta in fondo a un altro ("The Disappearance of Eleanor Rigby: Her") può essere un'altra opera.
        if exactYear, l.fit != .none, l.alone || (l.last && names[0].joined.count > 4) { return .yes }
        if exactYear, second == .exact { return .yes }
        // "Klub Rvacu-Fight.Club.1999": titolo tradotto e originale uniti da un trattino senza spazi.
        if exactYear, let h = p.hyphen, names[0].tokens.count > 1, fit(h) == .exact { return .yes }
        return .unsure
    }

    private func series(_ r: Release, _ p: Parts) -> Verdict {
        if r.content == .none { return .no }
        if foreign.contains(p.key) { return .no }
        if let y = p.years.first, let mine = title.year {
            // L'anno distingue i remake; può essere anche quello della stagione, quindi più avanti va bene se lì non inizia un'omonima.
            let seasons: [Int] = switch r.content { case .seasons(let s): Array(s); case .episodes(let s, _): [s]; default: [] }
            let own = abs(y - mine) <= 1 && !rivals.contains(y) || y == mine || seasons.contains { s in title.seasonYears?[s].map { abs($0 - y) <= 1 } == true }
            if !own, y < mine - 1 || rivals.contains(where: { $0 > mine && $0 <= y }) { return .no }
        }
        var segs = p.segments
        // "US" e "UK" dopo il nome dicono quale versione è.
        if let last = segs.last.map(Self.merged), let c = last.last, ["us", "usa", "uk"].contains(c), fit(p.all) != .exact {
            let country = (title.country ?? "").lowercased()
            if !country.isEmpty, !country.contains(c == "uk" ? "united kingdom" : "united states") { return .no }
            segs[segs.count - 1] = Array(last.dropLast()); segs.removeAll(where: \.isEmpty)
        }
        if aliases.contains(p.key) { return .yes }
        let l = look(segs)
        if l.fit == .exact, l.alone || l.last { return .yes }
        if l.fit == .article, l.alone, title.year != nil, p.years.contains(title.year!) { return .yes }
        if l.fit == .article || l.fit == .typo, l.alone, names[0].tokens.count > 1 || l.fit == .typo { return p.segments.count == 1 ? .unsure : .yes }
        return .unsure
    }

    /// Quando il catalogo non conosce il nome: inizia col titolo e l'anno è proprio quello, quindi è un sottotitolo.
    func startsWithTitle(_ p: Parts) -> Bool {
        guard let y = title.year, p.years.contains(y) else { return false }
        let k = Self.merged(p.all)
        return names.contains { k.starts(with: $0.tokens) && $0.joined.count >= 4 }
    }

    /// Vale la pena chiedere al catalogo solo se il nome ha qualcosa in comune, prima di tutto.
    func overlap(_ r: Release) -> Double {
        let t = Set(Self.merged(parts(r.name).all)), n = names.map { Set($0.tokens.filter { !Self.articles.contains($0) }) }
        return n.map { $0.isEmpty ? 0 : Double($0.intersection(t).count) / Double($0.count) }.max() ?? 0
    }
}
