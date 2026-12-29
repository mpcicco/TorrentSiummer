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
    public var subsEng = false     // "titolo sub eng": è già il normale, ma va tolto dal titolo
    public var subsIta = false     // "titolo sub ita": audio originale, sottotitoli in italiano

    public var original = false    // "titolo in lingua originale": non dedurre l'audio da come è scritto il titolo

    private static let langs: [String: String] = [
        "ita": "ita", "italiano": "ita", "italian": "ita", "eng": "eng", "inglese": "eng", "english": "eng",
        "fra": "fra", "francese": "fra", "spa": "spa", "spagnolo": "spa", "ger": "ger", "tedesco": "ger", "giapponese": "jpn", "jpn": "jpn",
    ]
    private static let episode = rx(#"\b(?:s|stagione |season )(\d{1,2}),? ?(?:e|ep|episodio |episodi |episode |episodes )(\d{1,3})((?: ?(?:-|,|e|ep|,e) ?\d{1,3})*)\b"#)
    private static let cross = rx(#"\b(\d{1,2})x(\d{1,3})(?:-(\d{1,3}))?\b"#)
    private static let season = rx(#"\b(?:s|stagione |stagioni |season |seasons )(\d{1,2})((?: ?(?:-|,| e | s|,s|-s) ?\d{1,2})*)\b"#)
    private static let all = rx(#"\b(?:tutte le stagioni|tutte|serie completa|completa)\s*$"#)

    private static func subs(_ l: String) -> NSRegularExpression {
        rx("(?<=\\S)[ ,]+(?:con |in )?(?:i )?(?:(?:sub|subs|subbed|sottotitoli|sottotitolat[oaie])[ -]?(?:in )?(?:\(l))|(?:\(l))[ -]?subs?)(?![\\p{L}\\d])")
    }
    private static let subsItaRx = subs("ita|italiano|italiani|italian"), subsEngRx = subs("eng|en|inglese|inglesi|english")
    private static let subsBare = rx(#"(?<=\S)[ ,]+(?:con sottotitoli|sottotitolat[oaie])(?![\p{L}\d])"#)

    private static let originalRx = rx(#"(?<=\S)[ ,]+(?:in (?:lingua |audio )?|con audio |audio |lingua )originale(?![\p{L}\d])"#)

    public init(title: String, wanted: Wanted = .unspecified, language: String? = nil) {
        self.title = title; self.wanted = wanted; self.language = language
    }

    public init(_ raw: String) {
        var s = raw.trimmingCharacters(in: .whitespaces)
        title = ""; language = nil; wanted = .unspecified
        func cut(_ r: NSRegularExpression) -> Bool {
            guard s.has(r) else { return false }
            s = s.removing(r, with: " ").trimmingCharacters(in: .whitespaces); return true
        }
        subsIta = cut(Self.subsItaRx); subsEng = cut(Self.subsEngRx)
        if !subsEng, !subsIta { subsIta = cut(Self.subsBare) }
        original = cut(Self.originalRx)
        takeLanguage(&s)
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
        if language == nil { takeLanguage(&s) }   // "dark ita s2"
        title = s.split(separator: " ").joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,-"))
    }

    /// La lingua dell'audio, se è l'ultima parola.
    private mutating func takeLanguage(_ s: inout String) {
        var words = s.split(separator: " ").map(String.init)
        guard words.count > 1, let l = Self.langs[words.last!.lowercased()] else { return }
        language = l; words.removeLast()
        if words.count > 1, ["in", "audio"].contains(words.last!.lowercased()) { words.removeLast() }
        s = words.joined(separator: " ")
    }

    /// Cosa è stato capito, da mostrare mentre si scrive. `asked` = richiesto con una parola, altrimenti è il valore normale.
    public struct Tag: Equatable, Sendable { public let icon: String, text: String, asked: Bool }
    public var tags: [Tag] { tags(deduced: nil) }
    /// `deduced` = lingua ricavata dal titolo, vedi `audio(for:_:)`.
    public func tags(deduced: String?) -> [Tag] {
        guard !title.isEmpty else { return [] }
        let names = ["ita": "italiano", "eng": "inglese", "fra": "francese", "spa": "spagnolo", "ger": "tedesco", "jpn": "giapponese"]
        var t = [Tag(icon: "speaker.wave.2", text: "Audio " + ((language ?? deduced).map { names[$0] ?? $0 } ?? "originale") + (language == nil && deduced != nil ? ", dal titolo" : ""), asked: language != nil || deduced != nil || original)]
        if subsIta { t.append(Tag(icon: "captions.bubble", text: "Sottotitoli in italiano", asked: true)) }
        if subsEng { t.append(Tag(icon: "captions.bubble", text: "Sottotitoli in inglese, di solito inclusi", asked: true)) }
        func list(_ n: [Int]) -> String { n.count > 2 && n.last! - n[0] == n.count - 1 ? "\(n[0])-\(n.last!)" : n.map(String.init).joined(separator: ", ") }
        switch wanted {
        case .unspecified: break
        case .allSeasons: t.append(Tag(icon: "rectangle.stack", text: "Tutte le stagioni", asked: true))
        case .seasons(let s): t.append(Tag(icon: "rectangle.stack", text: "Stagion\(s.count == 1 ? "e" : "i") \(list(s))", asked: true))
        case .episodes(let s, let e): t.append(Tag(icon: "rectangle.stack", text: "Stagione \(s), episod\(e.count == 1 ? "io" : "i") \(list(e))", asked: true))
        }
        return t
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
