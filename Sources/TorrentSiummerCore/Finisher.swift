import Foundation

/// A download finito lo toglie dall'elenco di qBittorrent, lasciando i file dove sono. Quando non resta altro da scaricare chiude qBittorrent.
public actor Finisher {
    public static let shared = Finisher(check: .shared) { WebAPI() }

    private let check: FileCheck, api: @Sendable () -> WebAPI?
    private var session: Date?, finished = false   // in questa sessione di qBittorrent è finito almeno un download
    private var adding = 0, closing = false

    init(check: FileCheck, api: @escaping @Sendable () -> WebAPI?) { self.check = check; self.api = api }

    // MARK: Regole

    static let done: Set<String> = ["uploading", "stalledUP", "queuedUP", "forcedUP", "stoppedUP", "pausedUP"]
    static let stopped: Set<String> = ["stoppedDL", "pausedDL"]
    /// Qualche secondo dopo la fine, per lasciare che qBittorrent sistemi i file.
    static let settle: TimeInterval = 10

    /// `held`: download di cui non si sa ancora se sono falsi.
    static func finished(_ list: [WebAPI.Torrent], held: Set<String>, now: Date = .now) -> [WebAPI.Torrent] {
        list.filter { done.contains($0.state) && !held.contains($0.hash) && ($0.completion_on ?? 0) <= now.timeIntervalSince1970 - settle }
    }
    /// Quelli messi in pausa dall'utente non contano: li ritrova in pausa alla riapertura. Gli errori sì, perché vanno visti.
    static func nothingLeft(_ list: [WebAPI.Torrent]) -> Bool { list.allSatisfy { stopped.contains($0.state) } }

    // MARK: Controllo

    /// Un giro di controllo. `launched` è quando è stato aperto qBittorrent: se lo apri tu e non finisce nessun download, resta aperto.
    /// Restituisce true se lo ha chiuso.
    @discardableResult public func run(launched: Date) async -> Bool {
        guard !closing, let api = api() else { return false }
        if session != launched { session = launched; finished = false }
        // Prima dell'elenco: un link appena inviato può non esserci ancora.
        let waiting = await check.isWaiting
        guard let list = try? await api.torrents() else { return false }
        let over = Self.finished(list, held: await check.held(list))
        for t in over where (try? await api.remove(t.hash)) != nil {
            if (t.completion_on ?? 0) >= launched.timeIntervalSince1970 { finished = true }
        }
        // Si chiude solo al giro dopo, con un elenco riletto da capo.
        guard over.isEmpty, finished, !waiting, adding == 0, !closing, Self.nothingLeft(list) else { return false }
        closing = true
        defer { closing = false }
        guard (try? await api.shutdown()) != nil else { return false }
        for _ in 0..<120 where QBittorrent.isRunning() { try? await Task.sleep(for: .milliseconds(500)) }
        try? await Task.sleep(for: .seconds(1))   // lascia finire `restoreWindowState`, che parte alla chiusura
        return !QBittorrent.isRunning()
    }

    /// Mentre si invia un download qBittorrent non va chiuso; se si sta già chiudendo, aspetta che abbia finito.
    func addingStarted() async {
        adding += 1
        while closing { try? await Task.sleep(for: .milliseconds(200)) }
    }
    func addingEnded() { adding -= 1 }
}
