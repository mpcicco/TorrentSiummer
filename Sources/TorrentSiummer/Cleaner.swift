import AppKit
import TorrentSiummerCore

/// Il collegamento con qBittorrent, che serve alla cartella di film e serie, al controllo dei falsi e alla chiusura a fine download.
@MainActor final class Cleaner: ObservableObject {
    enum Status { case off, folderMissing, needsRestart, restarting, waiting, noAccess, active }
    @Published private(set) var status = Status.off   // della cartella
    @Published private(set) var link = Status.off     // del collegamento
    /// Chi ha scelto la cartella ha già il collegamento, quindi anche il controllo.
    @Published var fileCheck = UserDefaults.standard.bool(forKey: "fileCheck") {
        didSet { UserDefaults.standard.set(fileCheck, forKey: "fileCheck"); restartFailed = false; prepare(); Task { await refresh() } }
    }
    /// A download finito lo toglie dall'elenco; finiti tutti, chiude qBittorrent.
    @Published var autoClose = UserDefaults.standard.bool(forKey: "autoClose") {
        didSet { UserDefaults.standard.set(autoClose, forKey: "autoClose"); restartFailed = false; prepare(); Task { await refresh() } }
    }
    private var linkNeeded: Bool { folder != nil || fileCheck || autoClose }
    @Published var folder = UserDefaults.standard.string(forKey: "library") {
        didSet { UserDefaults.standard.set(folder, forKey: "library"); restartFailed = false; start(); Task { await refresh() } }
    }
    private(set) var library: Library?
    private var restartFailed = false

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

    var checkText: String {
        switch link {
        case .off, .folderMissing: return "Controlla cosa c'è davvero nei torrent che scarichi: se non è un video, li toglie."
        case .active: return "Attivo: se in un torrent non c'è un video, lo toglie e ti avvisa."
        case .needsRestart: return restartFailed ? "qBittorrent non si è chiuso: chiudilo tu, poi riaprilo." : "Si attiva al prossimo riavvio di qBittorrent."
        case .restarting: return "Riavvio qBittorrent…"
        case .waiting: return "Pronto, parte quando apri qBittorrent."
        case .noAccess: return "Usi già l'interfaccia web di qBittorrent: nelle sue impostazioni attiva “Ignora autenticazione per i client su localhost”."
        }
    }

    var closeText: String {
        guard autoClose else { return "Toglie dall'elenco i download finiti e, quando li ha finiti tutti, chiude qBittorrent. I file restano." }
        switch link {
        case .off, .folderMissing, .active: return "Attivo: toglie i download finiti e chiude qBittorrent dopo l'ultimo. I file restano."
        default: return checkText
        }
    }

    /// Da richiamare ogni pochi secondi.
    func closeIfFinished() {
        guard autoClose, link != .restarting, let q = Self.running.first else { return }
        let launched = q.launchDate ?? .distantPast
        Task { await Finisher.shared.run(launched: launched) }
    }
    private static var running: [NSRunningApplication] { NSRunningApplication.runningApplications(withBundleIdentifier: "org.qbittorrent.qBittorrent") }

    func start() {
        let old = library
        library = folder.map { Library(root: URL(fileURLWithPath: $0)) }
        Task { [library] in await old?.stop(); await library?.start() }
        prepare()
    }
    /// Da richiamare quando qBittorrent si chiude: solo allora si può cambiare la sua configurazione.
    func prepare() { WebAPI.prepare(enabled: linkNeeded) }
    func qBittorrentStarted() { Task { [library] in await library?.qBittorrentStarted() } }

    func choose() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = false; p.prompt = "Scegli"
        p.message = "Scegli la cartella dove tieni film e serie"
        p.directoryURL = folder.map { URL(fileURLWithPath: $0) } ?? QBittorrent.saveFolder
        if p.runModal() == .OK, let u = p.url { folder = u.path }
    }

    func restart() {
        link = .restarting
        if folder != nil { status = .restarting }
        Task {
            restartFailed = !(await QBittorrent.restart { prepare() })
            link = .waiting; await refresh()
        }
    }

    func refresh() async {
        guard link != .restarting else { return }
        let running = !Self.running.isEmpty
        let now: Status
        if !linkNeeded { now = .off }
        else if !running { now = .waiting }
        else if let api = WebAPI() { now = await api.works() ? .active : api.isOurs ? .waiting : .noAccess }
        else { now = .needsRestart }
        guard link != .restarting else { return }
        link = linkNeeded ? now : .off   // può essere cambiata nel frattempo
        status = folder.map { FileManager.default.fileExists(atPath: $0) ? link : .folderMissing } ?? .off
    }
}
