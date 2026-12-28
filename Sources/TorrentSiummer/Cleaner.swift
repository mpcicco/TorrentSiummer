import AppKit
import TorrentSiummerCore

/// La cartella di film e serie scelta nella guida, e lo stato del collegamento con qBittorrent.
@MainActor final class Cleaner: ObservableObject {
    enum Status { case off, folderMissing, needsRestart, restarting, waiting, noAccess, active }
    @Published private(set) var status = Status.off
    @Published var folder = UserDefaults.standard.string(forKey: "library") {
        didSet { UserDefaults.standard.set(folder, forKey: "library"); restartFailed = false; start(); Task { await refresh() } }
    }
    private var library: Library?, restartFailed = false

    var text: String {
        let f = folder.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? ""
        switch status {
        case .off: return "Quando elimini un titolo da qui, sparisce anche da qBittorrent."
        case .active: return "\(f): ciò che elimini da qui sparisce anche da qBittorrent."
        case .folderMissing: return "\(f) non si trova. Se è su un disco esterno, collegalo."
        case .needsRestart: return restartFailed ? "qBittorrent non si è chiuso: chiudilo tu, poi riaprilo." : "\(f): si attiva al prossimo riavvio di qBittorrent."
        case .restarting: return "Riavvio qBittorrent…"
        case .waiting: return "\(f): pronto, parte quando apri qBittorrent."
        case .noAccess: return "Usi già l'interfaccia web di qBittorrent: nelle sue impostazioni attiva “Ignora autenticazione per i client su localhost”."
        }
    }

    func start() {
        let old = library
        library = folder.map { Library(root: URL(fileURLWithPath: $0)) }
        Task { [library] in await old?.stop(); await library?.start() }
        prepare()
    }
    /// Da richiamare quando qBittorrent si chiude: solo allora si può cambiare la sua configurazione.
    func prepare() { WebAPI.prepare(enabled: folder != nil) }
    func qBittorrentStarted() { Task { [library] in await library?.qBittorrentStarted() } }

    func choose() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = false; p.prompt = "Scegli"
        p.message = "Scegli la cartella dove tieni film e serie"
        p.directoryURL = folder.map { URL(fileURLWithPath: $0) } ?? QBittorrent.saveFolder
        if p.runModal() == .OK, let u = p.url { folder = u.path }
    }

    func restart() {
        status = .restarting
        Task {
            restartFailed = !(await QBittorrent.restart { prepare() })
            status = .waiting; await refresh()
        }
    }

    func refresh() async {
        guard status != .restarting else { return }
        guard let folder else { status = .off; return }
        guard FileManager.default.fileExists(atPath: folder) else { status = .folderMissing; return }
        let running = !NSRunningApplication.runningApplications(withBundleIdentifier: "org.qbittorrent.qBittorrent").isEmpty
        let now: Status
        if !running { now = .waiting }
        else if let api = WebAPI() { now = await api.works() ? .active : api.isOurs ? .waiting : .noAccess }
        else { now = .needsRestart }
        if status != .restarting, self.folder == folder { status = now }
    }
}
