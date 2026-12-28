import Foundation

func rx(_ s: String) -> NSRegularExpression { try! NSRegularExpression(pattern: s, options: [.caseInsensitive]) }

extension String {
    /// Tutti i match, ciascuno come elenco di gruppi (0 = match intero).
    func groups(_ r: NSRegularExpression) -> [[String?]] {
        let ns = self as NSString
        return r.matches(in: self, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? nil : ns.substring(with: m.range(at: $0)) }
        }
    }
    func has(_ r: NSRegularExpression) -> Bool { r.firstMatch(in: self, range: NSRange(location: 0, length: (self as NSString).length)) != nil }
    func removing(_ r: NSRegularExpression, with t: String = " ") -> String {
        r.stringByReplacingMatches(in: self, range: NSRange(location: 0, length: (self as NSString).length), withTemplate: t)
    }
}

/// "Dune: Part Two" e "Dune.Part.2" diventano gli stessi token.
public func titleTokens(_ s: String) -> [String] {
    let folded = s.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US")).lowercased()
        .replacingOccurrences(of: "&", with: " and ")
        .replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "").replacingOccurrences(of: "`", with: "")
    var t = folded.split { !($0.isLetter || $0.isNumber) }.map(String.init)
    let nums = ["one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "i": "1", "ii": "2", "iii": "3", "iv": "4", "v": "5"]
    for i in t.indices {
        if t[i] == "volume" { t[i] = "vol" }
        if i > 0, ["part", "chapter", "vol"].contains(t[i - 1]), let n = nums[t[i]] { t[i] = n }
    }
    return t
}

public func formatSize(_ b: Int64) -> String {
    let gb = Double(b) / 1_000_000_000
    return gb >= 1 ? String(format: "%.1f GB", locale: Locale(identifier: "it_IT"), gb) : "\(b / 1_000_000) MB"
}
