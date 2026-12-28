import AppKit
import Foundation

/// Quello che serve sul Mac perché TorrentSiummer funzioni, controllato ogni volta da capo.
public struct Setup: Sendable, Equatable {
    public var qBittorrent: Bool, searchEngine: Bool, python: Bool, plugins: Int
    public var ready: Bool { qBittorrent && searchEngine && python && plugins > 0 }

    public static func check() -> Setup {
        Setup(qBittorrent: QBittorrent.app != nil,
              searchEngine: FileManager.default.fileExists(atPath: Paths.nova.appending(path: "helpers.py").path),
              python: Python.path != nil, plugins: Engines.installed().count)
    }
}

public enum Python {
    /// Quello scelto in qBittorrent, altrimenti il primo che si trova.
    public static var path: String? {
        find(configured: Paths.qbtSetting(#"Search\pythonExecutablePath"#), exists: FileManager.default.isExecutableFile, appleTools: appleToolsInstalled)
    }

    /// /usr/bin/python3 esiste su ogni Mac, ma senza gli strumenti Apple è solo un segnaposto che apre una finestra di installazione.
    static func find(configured: String?, exists: (String) -> Bool, appleTools: () -> Bool) -> String? {
        let all = [configured ?? "", "/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/Library/Frameworks/Python.framework/Versions/Current/bin/python3", "/usr/bin/python3"]
        return all.first { $0.hasPrefix("/") && exists($0) && ($0 != "/usr/bin/python3" || appleTools()) }
    }
    private static func appleToolsInstalled() -> Bool { (try? QBittorrent.sh("/usr/bin/xcode-select", ["-p"])) == 0 }

    /// Apre la finestra con cui macOS installa gli strumenti che contengono Python.
    public static func install() { _ = try? QBittorrent.sh("/usr/bin/xcode-select", ["--install"]) }
}
