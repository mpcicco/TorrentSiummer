import CommonCrypto
import Foundation

/// Accesso locale a qBittorrent (la sua "interfaccia web"), l'unico modo per togliere un download mentre è aperto.
/// Risponde solo da questo Mac, con una password casuale. Si imposta a qBittorrent spento: da aperto riscriverebbe il file.
public struct WebAPI: Sendable {
    struct Access: Codable, Equatable { var port: Int, password: String }
    struct Torrent: Decodable, Sendable { var hash: String, name: String, content_path: String, state: String, magnet_uri: String?, added_on: Double?, infohash_v1: String?, save_path: String?, completion_on: Double? }
    struct File: Decodable, Sendable { var index: Int, name: String, size: Int64 }

    static let user = "torrentsiummer"
    static let header = "[Preferences]"
    static let accessFile = Paths.data.appending(path: "qbittorrent-accesso.json")

    // MARK: Configurazione

    static func value(_ ini: String, _ key: String) -> String? {
        ini.components(separatedBy: "\n").first { $0.hasPrefix(key + "=") }.map { String($0.dropFirst(key.count + 1)) }
    }

    /// nil = non c'è niente da cambiare: è già a posto, oppure l'utente usa l'interfaccia web per conto suo e non va toccata.
    static func enabling(_ ini: String, _ a: Access, hash: String) -> String? {
        if value(ini, #"WebUI\Enabled"#) == "true" { return nil }
        let keys = [#"WebUI\Enabled=true"#, #"WebUI\Address=127.0.0.1"#, #"WebUI\Port=\#(a.port)"#, #"WebUI\Username=\#(user)"#, #"WebUI\Password_PBKDF2="@ByteArray(\#(hash))""#]
        var l = removingKeys(ini, keys.map { String($0[...$0.firstIndex(of: "=")!]) })
        if let i = l.firstIndex(of: header) { l.insert(contentsOf: keys, at: i + 1) } else { l = [header] + keys + [""] + l }
        return l.joined(separator: "\n")
    }

    /// Toglie solo ciò che ha messo TorrentSiummer.
    static func disabling(_ ini: String) -> String? {
        guard value(ini, #"WebUI\Username"#) == user else { return nil }
        return removingKeys(ini, ["Enabled", "Address", "Port", "Username", "Password_PBKDF2"].map { #"WebUI\\#($0)="# }).joined(separator: "\n")
    }
    private static func removingKeys(_ ini: String, _ keys: [String]) -> [String] {
        ini.components(separatedBy: "\n").filter { l in !keys.contains { l.hasPrefix($0) } }
    }

    /// Il formato di qBittorrent: sale e PBKDF2-SHA512 con 100000 giri, in base64.
    static func passwordHash(_ password: String, salt: [UInt8] = (0..<16).map { _ in .random(in: 0...255) }) -> String {
        var out = [UInt8](repeating: 0, count: 64)
        CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, password.utf8.count, salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512), 100_000, &out, out.count)
        return Data(salt).base64EncodedString() + ":" + Data(out).base64EncodedString()
    }

    private static func access(_ file: URL) -> Access? { try? JSONDecoder().decode(Access.self, from: Data(contentsOf: file)) }

    /// Allinea la configurazione di qBittorrent alla scelta dell'utente. Non fa nulla se è aperto: va richiamata quando si chiude.
    public static func prepare(enabled: Bool) { prepare(enabled: enabled, config: QBittorrent.configFile, accessFile: accessFile) }
    static func prepare(enabled: Bool, config: URL, accessFile: URL) {
        guard !QBittorrent.isRunning(), let ini = try? String(contentsOf: config, encoding: .utf8) else { return }
        if !enabled {
            if let t = disabling(ini) { try? t.write(to: config, atomically: true, encoding: .utf8) }
            return
        }
        let a = Access(port: .random(in: 49_200...64_000), password: UUID().uuidString)
        // Se l'accesso è nostro ma la password è andata persa, si rifà da capo.
        let base = access(accessFile) == nil ? disabling(ini) ?? ini : ini
        guard let t = enabling(base, a, hash: passwordHash(a.password)), let d = try? JSONEncoder().encode(a) else { return }
        try? FileManager.default.removeItem(at: accessFile)
        guard FileManager.default.createFile(atPath: accessFile.path, contents: d, attributes: [.posixPermissions: 0o600]) else { return }
        try? t.write(to: config, atomically: true, encoding: .utf8)
    }

    // MARK: Richieste

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.connectionProxyDictionary = [:]; c.timeoutIntervalForRequest = 5
        return URLSession(configuration: c)
    }()
    let base: URL, password: String?

    /// nil se qBittorrent non ha l'interfaccia attiva.
    public init?() { self.init(config: QBittorrent.configFile, accessFile: Self.accessFile) }
    init?(config: URL, accessFile: URL) {
        guard let ini = try? String(contentsOf: config, encoding: .utf8), Self.value(ini, #"WebUI\Enabled"#) == "true" else { return nil }
        let scheme = Self.value(ini, #"WebUI\HTTPS\Enabled"#) == "true" ? "https" : "http"
        base = URL(string: "\(scheme)://127.0.0.1:\(Self.value(ini, #"WebUI\Port"#).flatMap { Int($0) } ?? 8080)/api/v2/")!
        password = Self.value(ini, #"WebUI\Username"#) == Self.user ? Self.access(accessFile)?.password : nil
    }

    func call(_ path: String, _ form: [String: String]? = nil) async throws -> Data {
        func once() async throws -> (Data, Int) {
            var r = URLRequest(url: URL(string: path, relativeTo: base)!)
            if let form { r.httpMethod = "POST"; r.httpBody = Self.encode(form) }
            let (d, resp) = try await Self.session.data(for: r)
            return (d, (resp as? HTTPURLResponse)?.statusCode ?? 0)
        }
        var (d, code) = try await once()
        if code == 401 || code == 403, let password {
            var r = URLRequest(url: URL(string: "auth/login", relativeTo: base)!)
            r.httpMethod = "POST"; r.httpBody = Self.encode(["username": Self.user, "password": password])
            _ = try await Self.session.data(for: r)
            (d, code) = try await once()
        }
        guard (200..<300).contains(code) else { throw QBittorrent.Failure(text: "qBittorrent non dà accesso ai download (codice \(code)).") }
        return d
    }
    private static func encode(_ f: [String: String]) -> Data {
        Data(f.map { "\($0)=\($1.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")" }.joined(separator: "&").utf8)
    }

    func torrents() async throws -> [Torrent] { try JSONDecoder().decode([Torrent].self, from: await call("torrents/info")) }
    /// Toglie il download dall'elenco. I file si cancellano solo per i falsi appena aggiunti da TorrentSiummer.
    func remove(_ hash: String, files: Bool = false) async throws { _ = try await call("torrents/delete", ["hashes": hash, "deleteFiles": files ? "true" : "false"]) }
    func files(_ hash: String) async throws -> [File] { try JSONDecoder().decode([File].self, from: await call("torrents/files?hash=\(hash)")) }
    /// Non scarica questi file del torrent.
    func skip(_ hash: String, _ files: [Int]) async throws { _ = try await call("torrents/filePrio", ["hash": hash, "id": files.map(String.init).joined(separator: "|"), "priority": "0"]) }
    /// Chiude qBittorrent, senza la richiesta di conferma che farebbe la sua finestra.
    func shutdown() async throws { _ = try await call("app/shutdown", [:]) }
    public var isOurs: Bool { password != nil }
    public func works() async -> Bool { (try? await torrents()) != nil }
}
