import AppKit
import Foundation

public enum QBittorrent {
    /// Ovunque sia installato.
    public static var app: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: "org.qbittorrent.qBittorrent") }
    /// Solo per le prove: profilo e cartella separati da quelli veri.
    static let testProfile = ProcessInfo.processInfo.environment["SIUMMER_QBT_PROFILE"]

    public static var saveFolder: URL {
        if let p = testProfile { return URL(fileURLWithPath: p).appending(path: "download") }
        return URL(fileURLWithPath: Paths.qbtSetting(#"Session\DefaultSavePath"#) ?? NSHomeDirectory() + "/Downloads")
    }

    public static func freeSpace() -> Int64 {
        if testProfile != nil, let f = ProcessInfo.processInfo.environment["SIUMMER_FREE"].flatMap({ Int64($0) }) { return f }
        var u = saveFolder
        while !FileManager.default.fileExists(atPath: u.path), u.path != "/" { u.deleteLastPathComponent() }
        return ((try? FileManager.default.attributesOfFileSystem(forPath: u.path))?[.systemFreeSize] as? NSNumber)?.int64Value ?? .max
    }
    /// Margine lasciato al sistema.
    public static let reserve: Int64 = 5_000_000_000

    public struct Failure: LocalizedError { let text: String; public var errorDescription: String? { text } }

    @discardableResult
    static func sh(_ exe: String, _ args: [String]) throws -> Int32 {
        let p = Process(); p.executableURL = URL(fileURLWithPath: exe); p.arguments = args
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        try p.run(); p.waitUntilExit(); return p.terminationStatus
    }

    static func isRunning() -> Bool {
        (try? sh("/usr/bin/pgrep", testProfile.map { ["-f", "profile=\($0)"] } ?? ["-x", "qbittorrent"])) == 0
    }

    // MARK: Avvio minimizzato

    static var configFile: URL {
        testProfile.map { URL(fileURLWithPath: $0).appending(path: "qBittorrent/config/qBittorrent.ini") } ?? Paths.home.appending(path: ".config/qBittorrent/qBittorrent.ini")
    }
    private static let savedKey = testProfile == nil ? "qbtWindowState" : "qbtWindowStateTest"

    /// Cambia (o toglie, con nil) `StartUpWindowState` lasciando intatto tutto il resto. Restituisce anche il valore di prima.
    static func settingWindowState(_ ini: String, _ value: String?) -> (text: String, old: String?) {
        let key = "StartUpWindowState="
        var l = ini.components(separatedBy: "\n"), old: String?
        if let i = l.firstIndex(where: { $0.hasPrefix(key) }) {
            old = String(l[i].dropFirst(key.count))
            if let value { l[i] = key + value } else { l.remove(at: i) }
        } else if let value {
            if let g = l.firstIndex(of: "[GUI]") { l.insert(key + value, at: g + 1) } else { l = ["[GUI]", key + value, ""] + l }
        }
        return (l.joined(separator: "\n"), old)
    }

    /// Solo a qBittorrent spento: da aperto riscriverebbe il file. "Minimized" è l'unico valore con cui non passa in primo piano.
    static func startMinimized() {
        guard let ini = try? String(contentsOf: configFile, encoding: .utf8) else { return }
        let (text, old) = settingWindowState(ini, "Minimized")
        guard old != "Minimized" else { return }
        UserDefaults.standard.set(old ?? "", forKey: savedKey)
        try? text.write(to: configFile, atomically: true, encoding: .utf8)
    }

    /// Rimette la scelta dell'utente. Da chiamare quando qBittorrent si chiude e all'avvio di TorrentSiummer.
    public static func restoreWindowState() {
        guard let old = UserDefaults.standard.string(forKey: savedKey), !isRunning(),
              let ini = try? String(contentsOf: configFile, encoding: .utf8) else { return }
        do {
            try settingWindowState(ini, old.isEmpty ? nil : old).text.write(to: configFile, atomically: true, encoding: .utf8)
            UserDefaults.standard.removeObject(forKey: savedKey)
        } catch {}
    }

    /// Avvia qBittorrent minimizzato; se nei primi secondi prova comunque a prendere il focus, lo nasconde e lo restituisce.
    @MainActor static func launchHidden(_ url: URL) async throws {
        startMinimized()
        let c = NSWorkspace.OpenConfiguration()
        c.activates = false; c.hides = true; c.addsToRecentItems = false
        if let p = testProfile {
            c.createsNewApplicationInstance = true
            c.arguments = ["--profile=\(p)", "--confirm-legal-notice", "--no-splash", "--torrenting-port=51999"]
        } else { c.arguments = ["--no-splash"] }
        var front = NSWorkspace.shared.frontmostApplication
        let app = try await NSWorkspace.shared.openApplication(at: url, configuration: c)
        Task { @MainActor in
            for _ in 0..<200 where !app.isTerminated {   // 4 secondi
                let now = NSWorkspace.shared.frontmostApplication
                if now?.processIdentifier == app.processIdentifier { app.hide(); front?.activate() }
                else { front = now }
                try? await Task.sleep(for: .milliseconds(20))
            }
        }
    }

    /// Lo chiude e lo riapre in secondo piano, applicando nel mezzo `prepare`. false se non si è chiuso (per esempio chiede conferma).
    @MainActor public static func restart(prepare: () -> Void) async -> Bool {
        guard let app else { return false }
        NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier == "org.qbittorrent.qBittorrent" }.forEach { $0.terminate() }
        for _ in 0..<120 where isRunning() { try? await Task.sleep(for: .milliseconds(500)) }
        guard !isRunning() else { return false }
        try? await Task.sleep(for: .seconds(1))   // lascia finire `restoreWindowState`, che parte alla chiusura
        prepare()
        return (try? await launchHidden(app)) != nil
    }

    /// Canale locale su cui qBittorrent riceve i torrent dalle altre sue copie. Usarlo direttamente
    /// evita di avviare una seconda copia, che ruberebbe il focus.
    static var socketPath: String {
        (testProfile.map { $0 + "/qBittorrent/config" } ?? NSHomeDirectory() + "/Library/Preferences/qBittorrent") + "/ipc-socket"
    }

    static func message(_ urls: [String], savePath: String) -> Data {
        let body = Data((["@savePath=\(savePath)", "@skipDialog=1"] + urls.map { $0.replacingOccurrences(of: "|", with: "%7C") }).joined(separator: "|").utf8)
        return withUnsafeBytes(of: UInt32(body.count).bigEndian) { Data($0) } + body
    }

    /// true se qBittorrent ha confermato la ricezione.
    static func send(_ data: Data) -> Bool {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var on: Int32 = 1, tv = timeval(tv_sec: 5, tv_usec: 0), addr = sockaddr_un()
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, 4)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        addr.sun_family = sa_family_t(AF_UNIX)
        let path = Array(socketPath.utf8)
        guard path.count < MemoryLayout.size(ofValue: addr.sun_path) else { return false }
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: path) }
        let ok = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
        guard ok == 0 else { return false }
        var sent = 0
        while sent < data.count {
            let n = data.withUnsafeBytes { write(fd, $0.baseAddress! + sent, data.count - sent) }
            guard n > 0 else { return false }
            sent += n
        }
        var ack = Data(), buf = [UInt8](repeating: 0, count: 8)
        while ack.count < 3 { let n = read(fd, &buf, 8); guard n > 0 else { return false }; ack.append(contentsOf: buf[0..<n]) }
        return ack.starts(with: Data("ack".utf8))
    }

    /// Passa i torrent all'istanza aperta (la apre in secondo piano se serve) e controlla che li abbia presi.
    public static func add(_ releases: [Release]) async throws {
        await Finisher.shared.addingStarted()
        do { try await deliver(releases) } catch { await Finisher.shared.addingEnded(); throw error }
        await Finisher.shared.addingEnded()
    }
    private static func deliver(_ releases: [Release]) async throws {
        guard let app, let binary = Bundle(url: app)?.executableURL?.path else { throw Failure(text: "qBittorrent non è installato.") }
        let wasRunning = isRunning()
        if !wasRunning { try await launchHidden(app) }
        let msg = message(releases.map(\.downloadURL), savePath: saveFolder.path)
        var delivered = send(msg)
        for _ in 0..<(wasRunning ? 8 : 80) where !delivered {
            try await Task.sleep(for: .milliseconds(250))
            delivered = send(msg)
        }
        if !delivered {
            let front = NSWorkspace.shared.frontmostApplication
            var args = ["--skip-dialog=true", "--save-path=\(saveFolder.path)"]
            if let p = testProfile { args.append("--profile=\(p)") }
            let status = try sh(binary, args + releases.map(\.downloadURL))
            front?.activate()
            guard status == 0 else { throw Failure(text: "qBittorrent non ha accettato il download (codice \(status)).") }
        }

        // Con l'archivio SQLite (opzione avanzata di qBittorrent) non ci sono file da controllare: basta la conferma di ricezione.
        if testProfile == nil, Paths.qbtSetting(#"Session\ResumeDataStorageType"#) == "SQLite" { return }
        let backup = testProfile.map { URL(fileURLWithPath: $0).appending(path: "qBittorrent/data/BT_backup") }
            ?? Paths.nova.deletingLastPathComponent().appending(path: "BT_backup")
        var missing = Set(releases.compactMap(\.infoHash))
        for _ in 0..<60 {
            missing = missing.filter { !FileManager.default.fileExists(atPath: backup.appending(path: "\($0).fastresume").path) }
            if missing.isEmpty { return }
            try await Task.sleep(for: .milliseconds(250))
        }
        throw Failure(text: "Inviato a qBittorrent, ma \(missing.count) torrent non risultano aggiunti. Controlla la finestra di qBittorrent.")
    }
}
