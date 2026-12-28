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
    public let hdr: Bool, isCam: Bool, isUnplayable: Bool, isDubbed: Bool, isMulti: Bool
    public let languages: Set<String>
    public let content: Content

    public init(name: String, link: String, size: Int64, seeds: Int, site: String = "") {
        self.name = name; self.link = link; self.size = size; self.seeds = seeds; self.site = site
        // Punti e underscore come spazi, ma il trattino resta: serve per gli intervalli.
        let raw = name.lowercased().replacingOccurrences(of: ".", with: " ").replacingOccurrences(of: "_", with: " ")
        let flat = " " + raw.removing(rx(#"[^a-z0-9]+"#)) + " "

        if let p = flat.groups(rx(#"\b(2160|1440|1080|720|576|540|480|360)[pi]\b"#)).first { resolution = Int(p[1]!)! }
        else { resolution = flat.has(rx(#"\b(4k|uhd)\b"#)) ? 2160 : 0 }

        let web = flat.has(rx(#"\b(web|amzn|dsnp|atvp|hmax)\b"#))
        source = flat.has(rx(#"\b(bd|dv|uhd)?remux\b"#)) ? .remux
            : flat.has(rx(#"\b(web ?rip|hdrip)\b"#)) ? .webrip
            : flat.has(rx(#"\b(web ?dl)\b"#)) || web ? .webdl
            : flat.has(rx(#"\b(blu ?ray|bd ?rip|br ?rip)\b"#)) ? .bluray
            : flat.has(rx(#"\b(hdtv|pdtv)\b"#)) ? .hdtv : .unknown
        hdr = flat.has(rx(#"\b(hdr|hdr10|hdr10plus|dv|dovi|dolby vision)\b"#))

        // I marcatori contano solo dopo anno/stagione/risoluzione, così "Cam" (film) o "TS" nel titolo non ingannano.
        let tail = Self.technicalPart(flat)
        isCam = tail.has(rx(#"\b((new|hd|hq|clean)? ?cam ?(rip|audio)?|(hd|hq)? ?ts(rip)?|telesync|(hd)? ?tc(rip)?|telecine|(dvd|bd|web|hd)? ?scr(eener)?|r5|r6|p ?dvd(rip)?|pre ?dvd(rip)?|workprint|(ts|line) audio|hc|korsub|hall ?print)\b"#))
        // Formati che Plex su Apple TV non legge bene: AV1 (nessuna decodifica hardware), 3D, dischi interi.
        isUnplayable = tail.has(rx(#"\b(av1|3d|h?sbs|h?ou|iso|bdmv|bd ?(25|50|66|100)|(complete|full) (uhd )?blu ?ray|ai ?upscaled?|upscaled?|ai ?enhanced)\b"#))

        let audio = tail.removing(rx(#"\b(sub|subs|subbed|subtitles|vost|vostfr) ?(ita|eng|english|fr|french|esp|spa|spanish)?( (ita|eng|fre|spa|ger))*\b|\b(ita|eng|english|french|spanish|korean|multi|e) ?(sub|subs|subbed|subtitles?)\b|\bsub(ita|eng|esp)s?\b|\bmulti ?subs?\b"#))
        var l = Set<String>()
        for (code, p) in [("ita", "ita|italian|italiano|i?talian"), ("eng", "eng|english"), ("fra", "fra|fre|french|truefrench|vff|vf2|vfq|vfi|vof"),
                          ("spa", "spa|esp|spanish|latino|castellano|espanol"), ("ger", "ger|german|deutsch"), ("por", "por|portuguese|dublado|pt br"),
                          ("rus", "rus|russian|lostfilm"), ("hin", "hin|hindi|tamil|telugu|malayalam|kannada"), ("jpn", "jpn|jap|japanese"),
                          ("kor", "kor|korean"), ("chi", "chi|chinese|mandarin|cantonese"), ("pol", "pl|polish|lektor"), ("ukr", "ukr|ukrainian"),
                          ("tur", "tur|turkish"), ("dut", "dutch|nl"), ("swe", "swedish"), ("dan", "danish"), ("nor", "norwegian"), ("cze", "cz|czech")]
        where audio.has(rx("\\b(\(p))\\b")) { l.insert(code) }
        languages = l
        isDubbed = audio.has(rx(#"\b(dubbed|dub|dublado|doppiato)\b"#))
        isMulti = audio.has(rx(#"\b(multi|dual( audio)?|dl(?= (1080|2160))|multi ?audio)\b"#))
        content = Self.parseContent(raw)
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
        var n: [Int] = []
        for m in s.groups(rx(#"\bs(\d{1,2})(?: ?(?:-|to) ?s?(\d{1,2}))?\b"#)) + s.groups(rx(#"\b(?:seasons?|stagion[ei]) ?(\d{1,2})(?: ?(?:-|to|&|,|and|a) ?(\d{1,2}))*\b"#)) {
            n += [m[1], m[2]].compactMap { $0.flatMap { Int($0) } }
        }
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
