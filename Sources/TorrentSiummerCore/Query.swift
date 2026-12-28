import Foundation

public enum Mode: String, Codable, CaseIterable, Sendable {
    case quality, speed
    public var label: String { self == .speed ? "Velocità" : "Qualità" }
    public var minSeeds: Int { self == .speed ? 20 : 10 }
}

public enum Wanted: Codable, Equatable, Sendable {
    case unspecified
    case allSeasons
    case seasons([Int])
    case episodes(season: Int, [Int])
}

/// Quello che l'utente ha scritto, scomposto.
public struct Query: Codable, Equatable, Sendable {
    public var title: String
    public var wanted: Wanted
    public var language: String?   // nil = lingua originale
    public var subsIta = false     // "titolo sub ita": audio originale, sottotitoli in italiano

    private static let langs: [String: String] = [
        "ita": "ita", "italiano": "ita", "italian": "ita", "eng": "eng", "inglese": "eng", "english": "eng",
        "fra": "fra", "francese": "fra", "spa": "spa", "spagnolo": "spa", "ger": "ger", "tedesco": "ger", "giapponese": "jpn", "jpn": "jpn",
    ]
    private static let episode = rx(#"\b(?:s|stagione |season )(\d{1,2}),? ?(?:e|ep|episodio |episodi |episode |episodes )(\d{1,3})((?: ?(?:-|,|e|ep|,e) ?\d{1,3})*)\b"#)
    private static let cross = rx(#"\b(\d{1,2})x(\d{1,3})(?:-(\d{1,3}))?\b"#)
    private static let season = rx(#"\b(?:s|stagione |stagioni |season |seasons )(\d{1,2})((?: ?(?:-|,| e | s|,s|-s) ?\d{1,2})*)\b"#)
    private static let all = rx(#"\b(?:tutte le stagioni|tutte|serie completa|completa)\s*$"#)

    private static let subs = rx(#"(?<=\S)[ ,]+(?:con |in )?(?:i )?(?:(?:sub|subs|subbed|sottotitoli|sottotitolat[oaie])[ -]?(?:in )?(?:ita|italiano|italiani|italian)|(?:ita|italian)[ -]?subs?|con sottotitoli|sottotitolat[oaie])(?![\p{L}\d])"#)

    public init(title: String, wanted: Wanted = .unspecified, language: String? = nil) {
        self.title = title; self.wanted = wanted; self.language = language
    }

    public init(_ raw: String) {
        var s = raw.trimmingCharacters(in: .whitespaces)
        language = nil; wanted = .unspecified
        if s.has(Self.subs) { subsIta = true; s = s.removing(Self.subs, with: " ").trimmingCharacters(in: .whitespaces) }
        var words = s.split(separator: " ").map(String.init)
        if words.count > 1, let l = Self.langs[words.last!.lowercased()] {
            language = l; words.removeLast()
            if words.count > 1, words.last!.lowercased() == "in" { words.removeLast() }
            s = words.joined(separator: " ")
        }
        if let m = s.groups(Self.episode).first {
            wanted = .episodes(season: Int(m[1]!)!, Self.expand(first: Int(m[2]!)!, rest: m[3] ?? ""))
            s = s.removing(Self.episode)
        } else if let m = s.groups(Self.cross).first {
            let a = Int(m[2]!)!, b = m[3].flatMap { Int($0) } ?? a
            wanted = .episodes(season: Int(m[1]!)!, Array(a...max(a, b)))
            s = s.removing(Self.cross)
        } else if case let ms = s.groups(Self.season), !ms.isEmpty {
            wanted = .seasons(Array(Set(ms.flatMap { Self.expand(first: Int($0[1]!)!, rest: $0[2] ?? "") })).sorted())
            s = s.removing(Self.season)
        } else if s.has(Self.all), s.split(separator: " ").count > 1 {
            wanted = .allSeasons; s = s.removing(Self.all)
        }
        title = s.split(separator: " ").joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,-"))
    }

    /// "1", "-3" → 1,2,3 ; "1", ",3" → 1,3
    private static func expand(first: Int, rest: String) -> [Int] {
        var out = [first]
        for g in rest.groups(rx(#"([^\d]*)(\d+)"#)) {
            let n = Int(g[2]!)!
            if g[1]!.contains("-"), n > out.last! { out += (out.last! + 1)...n } else if !out.contains(n) { out.append(n) }
        }
        return out.sorted()
    }
}
