import Foundation

/// Un torrent trovato, con quello che si capisce dal suo nome.
public struct Release: Sendable, Equatable {
    public enum Source: Int, Comparable, Sendable {
        case unknown, hdtv, webrip, webdl, bluray, remux
        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
        public var label: String { ["", "HDTV", "WEBRip", "WEB-DL", "BluRay", "Remux"][rawValue] }
    }
    public enum Content: Equatable, Sendable { case none, seasons(ClosedRange<Int>), episodes(season: Int, ClosedRange<Int>), wholeSeries }

    public let name: String, link: String, site: String
    public let size: Int64
    public var seeds: Int
    public let resolution: Int
    public let source: Source
    public let hdr: Bool, hevc: Bool, isCam: Bool, isUnplayable: Bool, isDubbed: Bool, isMulti: Bool
    public let languages: Set<String>
    public let content: Content
    public let subsIta: Subs
    /// Sottotitoli italiani secondo il nome: `multi` = più lingue senza dire quali, di solito c'è anche l'italiano.
    public enum Subs: Int, Comparable, Sendable { case unknown, multi, declared
        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue } }

    public init(name: String, link: String, size: Int64, seeds: Int, site: String = "") {
        self.name = name; self.link = link; self.size = size; self.seeds = seeds; self.site = site
        // Punti e underscore come spazi, ma il trattino resta: serve per gli intervalli.
        // L'estensione ".ts" di una registrazione TV non è il "TS" delle riprese al cinema.
        let raw = name.lowercased().removing(rx(#"\.ts$"#), with: "").replacingOccurrences(of: ".", with: " ").replacingOccurrences(of: "_", with: " ")
        let flat = " " + raw.removing(rx(#"[^a-z0-9]+"#)) + " "

        if let p = flat.groups(rx(#"(?<!\d)(2160|1440|1080|720|576|540|480|360)[pi]"#)).first { resolution = Int(p[1]!)! }
        else {
            resolution = flat.has(rx(#"\b(4k|uhd|2160|38[0-4]\dx\d+)\b"#)) ? 2160
                : flat.has(rx(#"\b(full ?hd|fhd|1080|19[12]\dx\d+|1080i?p?i?)\b"#)) ? 1080 : 0
        }

        let web = flat.has(rx(#"\b(web|amzn|dsnp|atvp|hmax)\b"#))
        source = flat.has(rx(#"\b(bd|dv|uhd)?remux\b"#)) ? .remux
            : flat.has(rx(#"\b(web ?rip|hdrip)\b"#)) ? .webrip
            : flat.has(rx(#"\b(web ?dl)\b"#)) || web ? .webdl
            : flat.has(rx(#"\b(blu ?ray|bd ?rip|br ?rip)\b"#)) ? .bluray
            : flat.has(rx(#"\b(hdtv|pdtv)\b"#)) ? .hdtv : .unknown
        hdr = flat.has(rx(#"\b(hdr|hdr10|hdr10plus|dv|dovi|dolby vision)\b"#))

        hevc = flat.has(rx(#"\b(x ?265|h ?265|hevc)\b"#))

        // I marcatori contano solo dopo anno/stagione/risoluzione, così "Cam" (film) o "TS" nel titolo non ingannano.
        let tail = Self.technicalPart(flat)
        // "TC" e "TS" su un BluRay sono un montaggio o un formato, non una ripresa.
        let disc = source >= .bluray && !tail.has(rx(#"\b(hd ?(ts|tc|cam)|telesync|telecine|cam(rip)?)\b"#))
        isCam = !disc && tail.has(rx(#"\b((new|hd|hq|clean)? ?cam ?(rip|audio)?|(hd|hq)? ?ts(rip)?|telesync|(hd)? ?tc(rip)?|telecine|(dvd|bd|web|hd)? ?scr(eener)?|r5|r6|p ?dvd(rip)?|pre ?dvd(rip)?|workprint|(ts|line) audio|hc|korsub|hall ?print)\b"#))
        // Formati che Plex su Apple TV non legge bene: AV1 (nessuna decodifica hardware), 3D, dischi interi.
        // I finti video che sono programmi non vanno mai presi.
        isUnplayable = name.lowercased().has(rx(#"\.(exe|scr|msi|bat|lnk|rar|zip)\b|\.(com|cmd|pif|vbs|js|ps1|jar|apk|dmg|pkg|app|url|zipx|7z|ace|cab|tar|gz|wmv)$"#)) || tail.removing(rx(#"\b(season|stagione) (\d+ )?complete (?=blu ?ray)|\bcomplete (?=blu ?ray (bd ?rip|br ?rip|rip|\d{3,4}p))"#)).has(rx(#"\b(av1|\w*3d|\w*hsbs|4320p|8k|h?sbs|h?ou|iso|bdmv|bd ?(25|50|66|100)|(complete|full) (uhd )?blu ?ray|ai ?upscaled?|upscaled?|ai ?enhanced)\b"#))

        // "REMUX-Fra", "H 265-pl": in fondo, dopo il codec, è la sigla del gruppo troncata.
        let ends = name.lowercased().groups(rx(#"(?:remux|avc|hevc|x26[45]|h[ .]?26[45])-([a-z]{2,3})$"#)).first?[1]
        let voices = (ends.map { String(tail.trimmingCharacters(in: .whitespaces).dropLast($0.count)) + " " } ?? tail)
            .removing(rx(#"\b\d{1,2} ?x? ?(?=(ita|eng|rus|ukr|spa|fre|fra|ger|jpn|jap|pol|por|chi|kor|hin|cze|tur)\b)"#))
        // "French BD" è il disco da cui viene il video, "So chi è stato" il titolo di un episodio.
        let audio = voices.removing(rx(#"\b(french|german|italian|spanish|japanese|korean) (?=bd\b)|\b(so|di|a) chi\b"#)).removing(rx(#"\b((en|eng|english|nl|dutch) )*(nl|dutch|en) ?(sub|subs|subtitles)\b"#)).removing(rx(#"\b(sub|subs|subbed|subtitles|vost|vostfr) ?(ita|eng|english|fr|french|esp|spa|spanish)?( (ita|eng|fre|spa|ger))*\b|\b(ita|eng|english|french|spanish|korean|multi|e) ?(sub|subs|subbed|subtitles?)\b(?! (ita|eng|english|spa|fre|ger))|\bsub(ita|eng|esp)s?\b|\bmulti ?subs?\b"#))
        var l = Set<String>()
        for (code, p) in [("ita", "ita|italian|italiano|i?talian"), ("eng", "eng|eg(?= ac3)|english|ingles|inglese|englisch|anglais|en(?! (espanol|castellano|latino|hd|streaming|vo))"), ("fra", "fra|fre|french|truefrench|vff|vf2|vfq|vfi|vof"),
                          ("spa", "spa|esp|spanish|latino|castellano|espanol"), ("ger", "ger|german|deutsch"), ("por", "por|portuguese|dublado|pt br"),
                          ("rus", "rus|russian|lostfilm"), ("hin", "hin|hindi|tamil|telugu|malayalam|kannada"), ("jpn", "jpn|jap|jp|japanese"),
                          ("kor", "kor|korean"), ("chi", "chi|zh|chinese|mandarin|cantonese"), ("pol", "pl|polish|lektor"), ("ukr", "ukr|ukrainian"),
                          ("tur", "tur|turkish"), ("dut", "dutch|nl"), ("swe", "swedish"), ("dan", "danish"), ("nor", "norwegian"), ("cze", "cz|czech")]
        where audio.has(rx("\\b(\(p))(?:\\d(?= \\d))?\\b")) { l.insert(code) }
        languages = l
        isDubbed = audio.has(rx(#"\b(dubbed|dub|dublado|doppiato)\b"#))
        isMulti = audio.has(rx(#"\b(multi|dual( audio)?|dl(?= (1080|2160))|multi ?audio)\b"#))
        content = Self.parseContent(raw)
        subsIta = Self.parseSubs(flat)
    }

    static func parseSubs(_ flat: String) -> Subs {
        let ita = "(?:nu ?)?(?:ita|italian|italiano|italiani)", word = "(?:subs?|subbed|subtitles?|sottotitoli)"
        let any = "(?:(?:nu ?)?(?:ita|italian|italiano|italiani|eng?|eg|english|fra?|fre|french|spa?|esp|spanish|ger|german|de|por|rus|jpn|jap|kor|chi|chn|hun|pol|swe|nl|dutch|nordic|forced))"
        // "sub ita eng", "Eng Ger Ita Subs"; in "ITA ENG SUBS" l'italiano può essere solo l'audio.
        if flat.has(rx("\\b(?:\\w*multi ?)?\(word)(?: \(any))*? \(ita)\\b|\\bsub ?ita\\b|\\bita ?subs?\\b(?! \(any)\\b)|\\b\(ita) \(word)\\b(?! \(any)\\b)")) { return .declared }
        if flat.has(rx("\\b\(ita)(?: \(any))+ \(word)\\b(?! \(any)\\b)|\\b\(ita)(?: \(any))*(?: (?:[hx] ?26[45]|hevc|10 ?bit|ac3|e?ac3|dts|aac|[257] [01]|comm))+ \(word)\\b(?! \(any)\\b)|multi ?(?:dub |audio )?subs?\\b(?! \(any)\\b)|\\bmulti ?(?:language|lang)? subtitles\\b")) { return .multi }
        return .unknown
    }

    static func technicalPart(_ flat: String) -> String {
        let r = rx(#"\b((19|20)\d\d|s\d{1,2}(e\d+)?|season|\d{3,4}p|4k|uhd)\b"#)
        let ns = flat as NSString
        guard let m = r.firstMatch(in: flat, range: NSRange(location: 2, length: max(0, ns.length - 2))) else { return flat }
        return ns.substring(from: m.range.location)
    }

    static func parseContent(_ s: String) -> Content {
        func span(_ a: Int, _ b: Int?) -> ClosedRange<Int> { a...max(a, b ?? a) }
        if let m = s.groups(rx(#"\bs(\d{1,2}) ?-? ?ep?(\d{1,3})(?:(?: ?- ?e?p?| ?ep?| to e?)(\d{1,3}))?\b"#)).first {
            return .episodes(season: Int(m[1]!)!, span(Int(m[2]!)!, m[3].flatMap { Int($0) }))
        }
        if let m = s.groups(rx(#"\b(?:season|stagione) ?(\d{1,2})[ ,-]*(?:episode|episodio|ep) ?(\d{1,3})\b"#)).first { return .episodes(season: Int(m[1]!)!, span(Int(m[2]!)!, nil)) }
        if let m = s.groups(rx(#"\b(\d{1,2})x(\d{2,3})\b"#)).first { return .episodes(season: Int(m[1]!)!, span(Int(m[2]!)!, nil)) }
        // "S87 Joy" è un'etichetta di qualità, non una stagione.
        var n: [Int] = []
        for m in s.groups(rx(#"\bs(\d{1,2})(?: ?(?:-|to) ?s?(\d{1,2}))?\b"#)) + s.groups(rx(#"\b(?:seasons?|stagion[ei]) ?(\d{1,2})(?: ?(?:-|to|&|,|and|a) ?(\d{1,2}))*\b"#)) {
            n += [m[1], m[2]].compactMap { $0.flatMap { Int($0) } }
        }
        for (i, w) in [("one|first|prima", 1), ("two|second|seconda", 2), ("three|third|terza", 3), ("four|fourth|quarta", 4), ("five|fifth|quinta", 5), ("six|sixth|sesta", 6), ("seven|seventh|settima", 7), ("eight|eighth|ottava", 8), ("nine|ninth|nona", 9), ("ten|tenth|decima", 10)].map({ ($0.1, $0.0) })
        where n.isEmpty && s.has(rx("\\bseason ?(\(w))\\b|\\b(\(w)) (season|stagione)\\b")) { n = [i] }
        if n.isEmpty, let m = s.groups(rx(#"\b(\d{1,2})(?:st|nd|rd|th|ª|a|°)? ?(?:season|stagione|temporada|сезон)\b|\b(?:temporada|saison|staffel) ?(\d{1,2})\b"#)).first { n = [m[1], m[2]].compactMap { $0.flatMap { Int($0) } } }
        n.removeAll { $0 > 60 }
        if let a = n.min(), let b = n.max() { return .seasons(a...b) }
        return s.has(rx(#"\b(complete|completa|integrale)\b"#)) ? .wholeSeries : .none
    }

    public var infoHash: String? {
        link.groups(rx(#"(?:btih:|/|^)([a-f0-9]{40})(?![a-f0-9])"#)).first?[1]?.lowercased()
    }

    /// Magnet se si conosce l'hash (anche per link .torrent come YTS), altrimenti il link così com'è.
    public var downloadURL: String {
        if link.hasPrefix("magnet:") || infoHash == nil { return link }
        let dn = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        let tr = ["udp://tracker.opentrackr.org:1337/announce", "udp://open.stealth.si:80/announce", "udp://tracker.torrent.eu.org:451/announce", "udp://exodus.desync.com:6969/announce"]
            .map { "&tr=" + $0.addingPercentEncoding(withAllowedCharacters: .alphanumerics)! }.joined()
        return "magnet:?xt=urn:btih:\(infoHash!)&dn=\(dn)\(tr)"
    }

    public var qualityLabel: String {
        [resolution == 2160 ? "4K" : resolution > 0 ? "\(resolution)p" : "", source.label, hdr ? "HDR" : ""].filter { !$0.isEmpty }.joined(separator: " ")
    }
}
