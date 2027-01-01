import AppKit
import TorrentSiummerCore
import SwiftUI

struct Watch: Codable, Identifiable {
    var id: UUID { request.id }
    var request: Request, available = false
    // Facoltativi: gli avvisi già salvati non li hanno.
    var note: String?    // esito dell'ultimo controllo
    var checked: Date?   // quando è stato fatto
}

struct Choice: Identifiable { let id = UUID(); let label: String; let run: @MainActor () -> Void }

@MainActor final class Model: ObservableObject {
    enum Phase { case typing, watching, cleaning, searching(String), message(icon: String, color: Color, title: String, lines: [String], choices: [Choice]) }

    @Published var text = "" { didSet { if text != oldValue { suggest() } } }
    @Published var mode = Mode.quality   // a ogni apertura si riparte da qui
    @Published private(set) var freeSpace = QBittorrent.freeSpace()
    @Published var suggestions: [Title] = []
    @Published var selected: Int?   // nessuno finché non lo scegli tu
    @Published private(set) var pickNeeded = false   // Invio premuto senza aver scelto
    @Published var selectedChoice = 0
    @Published var phase: Phase = .typing { didSet { selectedChoice = 0 } }
    @Published var hint: String?
    @Published var focusTick = 0
    @Published private(set) var watches: [Watch] = []
    @Published private(set) var checking: UUID?   // titolo in attesa che sta controllando ora
    @Published var selectedWatch = 0
    @Published private(set) var update: Updater.Update?   // versione più recente di questa
    @Published private(set) var updating = false
    @Published var notificationsOff = false   // macOS non mostra gli avvisi di TorrentSiummer

    // Pulizia della cartella
    enum Folder { case none, loading, missing, ready([Shelf.Entry]) }
    @Published private(set) var folder = Folder.none
    @Published private(set) var marked: Set<String> = []
    @Published var emptyTrash = false   // a ogni apertura si riparte da qui
    @Published var selectedEntry = 0
    @Published private(set) var deleting = false

    var library: () -> Library? = { nil }, chooseFolder: () -> Void = {}, openAutomationSettings: () -> Void = {}
    var isVisible: () -> Bool = { true }, close: () -> Void = {}, notify: (String, String, UUID?) -> Void = { _, _, _ in }
    var askNotifications: () -> Void = {}, openNotificationSettings: () -> Void = {}
    private var suggestTask: Task<Void, Never>?, job: Task<Void, Never>?
    private var names: [String: LocalNames] = [:]   // codice IMDb → titoli tradotti già chiesti
    private var updateChecked = Date.distantPast
    private var checkingFiles = false, checkFilesAgain = false, fakes: [UUID: Request] = [:]
    private let watchFile = Paths.data.appending(path: "attesa.json")

    nonisolated init() { Task { @MainActor in self.watches = (try? JSONDecoder().decode([Watch].self, from: Data(contentsOf: self.watchFile))) ?? [] } }

    func opened() {
        focusTick += 1
        freeSpace = QBittorrent.freeSpace()
        if !isVisible(), !isBusy { reset(); mode = .quality }
    }
    var isBusy: Bool { if deleting { return true }; if case .searching = phase { return true }; return false }
    func reset() { job?.cancel(); phase = .typing; text = ""; suggestions = []; hint = nil }

    // MARK: Digitazione

    private func suggest() {
        suggestTask?.cancel(); selected = nil; hint = nil; pickNeeded = false
        switch phase { case .message, .watching, .cleaning: phase = .typing; default: break }
        let q = Query(text)
        guard q.title.count >= 2 else { suggestions = []; return }
        suggestTask = Task {
            try? await Task.sleep(for: .milliseconds(220))
            if Task.isCancelled { return }
            do {
                let r = try await Catalog.search(q)
                if Task.isCancelled { return }
                // L'elenco può cambiare dopo la scelta: resta scelto lo stesso titolo, non la stessa riga.
                let picked = selected.flatMap { suggestions.indices.contains($0) ? suggestions[$0].id : nil }
                suggestions = r.prefix(4).map { q.localized($0, names[$0.id]) }
                selected = picked.flatMap { id in suggestions.firstIndex { $0.id == id } }
                hint = r.isEmpty ? "Nessun titolo con questo nome" : nil
                // I titoli tradotti arrivano dopo: l'elenco si vede subito, le righe restano le stesse.
                await learn(suggestions.map(\.id))
                if !Task.isCancelled { suggestions = suggestions.map { q.localized($0, names[$0.id]) } }
            } catch { if !Task.isCancelled { suggestions = []; hint = "Catalogo non raggiungibile, controlla la connessione" } }
        }
    }

    /// Chiede i titoli tradotti che non conosce ancora; se non arrivano si va avanti senza.
    private func learn(_ ids: [String]) async {
        let ask = ids.filter { names[$0] == nil }
        guard !ask.isEmpty, let found = try? await Catalog.localNames(ask) else { return }
        for id in ask { names[id] = found[id] ?? LocalNames() }
    }

    /// La lingua ricavata da come è scritto il titolo scelto, o il primo dell'elenco.
    var deduced: String? {
        let q = Query(text)
        guard q.language == nil, let t = selected.flatMap({ suggestions.indices.contains($0) ? suggestions[$0] : nil }) ?? suggestions.first else { return nil }
        return q.audio(for: t, names[t.id])
    }

    /// true = tasto gestito
    func handleKey(_ k: UInt16) -> Bool {
        if case .message(_, _, _, _, let c) = phase {
            switch k {
            case 123, 126: selectedChoice = max(0, selectedChoice - 1); return !c.isEmpty
            case 124, 125, 48: selectedChoice = c.isEmpty ? 0 : (selectedChoice + 1) % c.count; return !c.isEmpty
            case 36, 76: if c.indices.contains(selectedChoice) { c[selectedChoice].run() } else { reset(); close() }; return true
            default: return false
            }
        }
        if case .watching = phase {
            switch k {
            case 125, 48: selectedWatch = min(max(0, watches.count - 1), selectedWatch + 1); return true
            case 126: selectedWatch = max(0, selectedWatch - 1); return true
            case 36, 76: if watches.indices.contains(selectedWatch) { runWatch(watches[selectedWatch].id) }; return true
            default: return false
            }
        }
        if case .cleaning = phase {
            switch k {
            case 125, 48: selectedEntry = min(max(0, entries.count - 1), selectedEntry + 1); return true
            case 126: selectedEntry = max(0, selectedEntry - 1); return true
            case 49: if entries.indices.contains(selectedEntry) { mark([entries[selectedEntry]]) }; return true
            case 36, 76: return true   // eliminare chiede un clic, non un tasto premuto per sbaglio
            default: return deleting && k != 53
            }
        }
        guard case .typing = phase else { return k == 48 || k == 36 }
        switch k {
        case 48: mode = mode == .speed ? .quality : .speed; return true
        case 125: if !suggestions.isEmpty { selected = min(suggestions.count - 1, (selected ?? -1) + 1); pickNeeded = false }; return true
        case 126: selected = selected.map { max(0, $0 - 1) }; return true
        case 36, 76: if selected == nil { pickNeeded = !suggestions.isEmpty } else { submit() }; return true
        default: return false
        }
    }

    func submit() {
        guard let selected, suggestions.indices.contains(selected) else { return }
        let q = Query(text), t = suggestions[selected]
        if names[t.id] != nil { return go(t, q) }
        // Scelto prima che arrivassero i titoli tradotti: servono per capire la lingua.
        phase = .searching(t.shown)
        job = Task { await learn([t.id]); if !Task.isCancelled { go(t, q) } }
    }

    private func go(_ t: Title, _ q: Query) {
        let l = q.audio(for: t, names[t.id]), t = q.localized(t, names[t.id])
        if t.isSeries, q.wanted == .unspecified { return askSeason(t, q, l) }
        start(Request(title: t, wanted: q.wanted, mode: mode, language: l, subsIta: q.subsIta))
    }

    private func askSeason(_ t: Title, _ q: Query, _ language: String?) {
        phase = .searching("Leggo le stagioni di \(t.shown)")
        job = Task {
            let d = (try? await Catalog.details(t)) ?? t
            if Task.isCancelled { return }
            guard !d.seasons.isEmpty else { return show("exclamationmark.circle", .orange, "Stagioni sconosciute", ["Scrivila tu, per esempio “\(t.shown) s1”."]) }
            func go(_ l: String, _ w: Wanted) -> Choice { Choice(label: l) { [self] in start(Request(title: d, wanted: w, mode: mode, language: language, subsIta: q.subsIta)) } }
            show("rectangle.stack", .accentColor, "Quale stagione di \(t.shown)?", [], d.seasons.reversed().map { go("\($0)", .seasons([$0])) } + (d.seasons.count > 1 ? [go("Tutte", .allSeasons)] : []))
        }
    }

    // MARK: Ricerca e download

    func start(_ r: Request) {
        job?.cancel()
        phase = .searching(r.label)
        job = Task {
            do { let f = try await Finder.find(r); if !Task.isCancelled { decide(f) } }
            catch { if !Task.isCancelled { show("wifi.exclamationmark", .orange, "Ricerca non riuscita", [error.localizedDescription], [Choice(label: "Riprova") { self.start(r) }], alert: true) } }
        }
    }

    private func decide(_ f: Finder.Found) {
        let o = f.outcome()
        record(o, f.request.id)
        switch o {
        case .found(let p): checkSpace(p, f)
        case .fewSeeds(let p):
            show("tortoise", .orange, "C'è, ma con pochi seed", describe(p) + ["Sotto il minimo di \(f.request.mode.minSeeds) seed: può essere lento o non finire."],
                 [Choice(label: "Scarica comunque") { self.checkSpace(p, f) }, watchChoice(f.request, o)], alert: true)
        case .onlyCam:
            show("video.slash", .red, "Non ho trovato nulla di decente", ["Di \(f.request.label) girano solo versioni registrate al cinema."], originalChoice(f.request) + [watchChoice(f.request, o)], alert: true)
        case .nothing:
            show("magnifyingglass", .secondary, "Non ho trovato nulla", ["Nessuna versione di \(f.request.label) almeno in 1080p\(f.request.language == nil ? " in lingua originale" : " nella lingua richiesta")."], originalChoice(f.request) + [watchChoice(f.request, o)], alert: true)
        }
    }

    /// Se nella lingua voluta non c'è, propone quella originale.
    private func originalChoice(_ r: Request) -> [Choice] {
        guard let l = r.language, !r.title.originalLanguages.contains(l) else { return [] }
        return [Choice(label: "Cerca in lingua originale") { self.start(Request(title: r.title, wanted: r.wanted, mode: r.mode, language: nil, subsIta: r.subsIta == true)) }]
    }

    private func checkSpace(_ p: Plan, _ f: Finder.Found) {
        let free = QBittorrent.freeSpace()
        guard p.totalSize + QBittorrent.reserve > free else { return download(p, f.request) }
        phase = .searching("Cerco una versione che ci sta")
        job = Task {
            // Con tante stagioni i tentativi sono molti: non deve bloccare la finestra.
            let fit = await Task.detached { f.bestFitting(free - QBittorrent.reserve, insteadOf: p) }.value
            if Task.isCancelled { return }
            var c: [Choice] = [], lines = describe(p) + ["Servono \(formatSize(p.totalSize)), ne hai liberi \(formatSize(free))."]
            if let fit {
                lines.append("La \(f.request.mode == .speed ? "più veloce" : "migliore") che ci sta: \(summary(.found(fit)))")
                c.append(Choice(label: "Versione da \(formatSize(fit.totalSize))") { self.download(fit, f.request) })
            }
            c.append(Choice(label: "Annulla") { self.reset() })
            c.append(Choice(label: "Scarica comunque") { self.download(p, f.request) })
            show("externaldrive.badge.exclamationmark", .orange, "Spazio insufficiente", lines, c, alert: true)
        }
    }

    private func download(_ p: Plan, _ r: Request) {
        phase = .searching("Invio a qBittorrent")
        job = Task {
            do {
                let from = Date()
                try await QBittorrent.add(p.releases)
                await FileCheck.shared.expect(p.releases, r, from: from)
                checkFiles()
                removeWatch(r.id)
                show("checkmark.circle.fill", .green, "In download: \(r.label)", describe(p), alert: true)
            } catch { show("exclamationmark.triangle", .red, "Download non avviato", [error.localizedDescription], [Choice(label: "Riprova") { self.download(p, r) }], alert: true) }
        }
    }

    private func describe(_ p: Plan) -> [String] {
        guard let r = p.releases.first else { return [] }
        let head = p.releases.count == 1 ? [r.name, "\(r.qualityLabel)  ·  \(formatSize(r.size))  ·  \(r.seeds) seed"]
            : ["\(p.releases.count) torrent  ·  \(Set(p.releases.map(\.qualityLabel)).sorted().joined(separator: ", "))  ·  \(formatSize(p.totalSize))  ·  da \(p.releases.map(\.seeds).min()!) seed in su"]
        return head + p.notes + [p.subsNote].compactMap { $0 }
    }

    private func show(_ icon: String, _ color: Color, _ title: String, _ lines: [String], _ c: [Choice] = [], alert: Bool = false) {
        freeSpace = QBittorrent.freeSpace()
        phase = .message(icon: icon, color: color, title: title, lines: lines, choices: c)
        if alert, !isVisible() { notify(title, lines.first ?? "", nil) }
    }

    // MARK: Falsi

    /// Controlla cosa contengono i download appena avviati, finché ce ne sono da controllare.
    func checkFiles() {
        checkFilesAgain = true
        guard !checkingFiles else { return }
        checkingFiles = true
        Task {
            while checkFilesAgain {
                checkFilesAgain = false
                while await FileCheck.shared.isWaiting {
                    for f in await FileCheck.shared.check() { fakeFound(f) }
                    try? await Task.sleep(for: await FileCheck.shared.pause)
                }
            }
            checkingFiles = false
        }
    }

    func isFake(_ id: UUID) -> Bool { fakes[id] != nil }
    private func fakeFound(_ f: FileCheck.Fake) {
        let title = "Era un falso: \(f.request.label)", why = "Non conteneva un video\(f.kinds.isEmpty ? "" : " ma file " + f.kinds.joined(separator: ", ")). L'ho tolto da qBittorrent."
        // Non interrompe chi sta scrivendo o cercando altro.
        if isVisible(), case .message = phase {
            show("exclamationmark.shield", .orange, title, [f.name, why], [Choice(label: "Cerca un'altra versione") { self.start(f.request) }])
        } else { fakes[f.request.id] = f.request; notify(title, why, f.request.id) }
    }

    // MARK: Avvisi

    private func watchChoice(_ r: Request, _ o: Outcome) -> Choice {
        let note = summary(o)
        return Choice(label: "Avvisami quando esce") { [self] in
            askNotifications()
            if !watches.contains(where: { $0.request.title.id == r.title.id && $0.request.wanted == r.wanted }) { watches.append(Watch(request: r, note: note, checked: .now)); saveWatches() }
            show("bell.badge", .accentColor, "Ti avviso io", ["Controllo ogni 6 ore se \(r.label) esce in buona qualità."])
        }
    }
    func toggleWatches() {
        if case .watching = phase { phase = .typing } else if !isBusy { selectedWatch = 0; phase = .watching; askNotifications() }
        focusTick += 1
    }
    func removeWatch(_ id: UUID) { watches.removeAll { $0.id == id }; selectedWatch = min(selectedWatch, max(0, watches.count - 1)); saveWatches() }
    func runWatch(_ id: UUID) { if let r = watches.first(where: { $0.id == id })?.request ?? fakes[id] { start(r) } }
    private func saveWatches() { try? JSONEncoder().encode(watches).write(to: watchFile, options: .atomic) }

    private func summary(_ o: Outcome) -> String {
        switch o {
        case .found(let p): return describe(p).dropFirst(p.releases.count == 1 ? 1 : 0).first ?? ""
        case .fewSeeds: return "C'è, ma con pochi seed"
        case .onlyCam: return "Solo versioni registrate al cinema"
        case .nothing: return "Non ancora in buona qualità"
        }
    }

    /// Annota l'esito di una ricerca, se riguarda un titolo in attesa.
    private func record(_ o: Outcome, _ id: UUID) {
        guard let i = watches.firstIndex(where: { $0.id == id }) else { return }
        if case .found = o { watches[i].available = true } else { watches[i].available = false }
        watches[i].note = summary(o); watches[i].checked = .now
        saveWatches()
    }

    /// Da solo controlla i titoli non ancora usciti; a richiesta (`all`) aggiorna anche quelli già disponibili.
    nonisolated func checkWatches(all: Bool = false) {
        Task { @MainActor in
            guard checking == nil else { return }
            defer { checking = nil }
            for w in watches where all || !w.available {
                guard watches.contains(where: { $0.id == w.id }) else { continue }   // tolto nel frattempo
                checking = w.id
                guard let f = try? await Finder.find(w.request), let now = watches.first(where: { $0.id == w.id }) else { continue }
                let o = f.outcome()
                record(o, w.id)
                if case .found = o, !now.available { notify("È uscito: \(w.request.label)", summary(o), w.id) }
            }
        }
    }

    // MARK: Pulizia

    var entries: [Shelf.Entry] { if case .ready(let e) = folder { return e }; return [] }
    var markedEntries: [Shelf.Entry] { entries.filter { marked.contains($0.id) } }

    func toggleCleaning() {
        if case .cleaning = phase { if !deleting { phase = .typing } } else if !isBusy { phase = .cleaning; loadFolder() }
        focusTick += 1
    }
    private func loadFolder() {
        marked = []; emptyTrash = false; selectedEntry = 0; freeSpace = QBittorrent.freeSpace()
        guard let l = library() else { folder = .none; return }
        folder = .loading
        Task { let e = await l.contents(); folder = e.map { .ready($0) } ?? .missing }
    }
    func pickFolder() { chooseFolder(); loadFolder() }

    /// Sceglie tutte le voci date, o le toglie se erano già tutte scelte.
    func mark(_ e: [Shelf.Entry]) {
        guard !deleting else { return }
        let ids = Set(e.map(\.id))
        if ids.isSubset(of: marked) { marked.subtract(ids) } else { marked.formUnion(ids) }
    }

    func deleteMarked() {
        let chosen = markedEntries, empty = emptyTrash
        guard !chosen.isEmpty, !deleting, let l = library() else { return }
        deleting = true
        Task {
            let r = await l.delete(chosen)
            var trash: Trash.Problem?
            if empty, !r.entries.isEmpty {
                try? await Task.sleep(for: .seconds(1))   // lascia che qBittorrent chiuda i file
                do { try await Trash.empty() } catch { trash = error as? Trash.Problem ?? .failed(error.localizedDescription) }
                try? await Task.sleep(for: .seconds(1))
            }
            deleting = false
            deleted(r, emptied: empty, trash)
        }
    }

    private func deleted(_ r: Library.Deleted, emptied: Bool, _ trash: Trash.Problem?) {
        let names = r.entries.map { $0.isSeries ? "\($0.title), \($0.label.lowercased())" : $0.title }
        let size = formatSize(r.entries.reduce(0) { $0 + $1.size })
        var lines = names.count > 4 ? names.prefix(3) + ["e altri \(names.count - 3)"] : names, choices: [Choice] = []
        var title = "Niente eliminato", icon = "exclamationmark.triangle", color = Color.orange
        if !names.isEmpty {
            let done = emptied && trash == nil
            title = done ? "Eliminati \(size)" : "Nel Cestino: \(size)"
            if r.problems.isEmpty, trash == nil { icon = "checkmark.circle.fill"; color = .green }
            switch trash {
            case nil: lines.append(done ? "Cestino svuotato: ora hai \(formatSize(QBittorrent.freeSpace())) liberi." : "Lo spazio si libera quando svuoti il Cestino.")
            case .notAllowed:
                lines.append("Il Cestino non è stato svuotato: macOS non permette a TorrentSiummer di usare il Finder.")
                choices.append(Choice(label: "Apri le impostazioni") { self.openAutomationSettings() })
            case .failed(let why): lines.append("Il Cestino non è stato svuotato del tutto. \(why)")
            }
        }
        lines += r.problems.prefix(4)
        // Se intanto è passato ad altro, non lo interrompe.
        if case .cleaning = phase { show(icon, color, title, lines, choices, alert: true) } else { notify(title, lines.last ?? "", nil) }
    }

    // MARK: Aggiornamenti

    /// Una volta al giorno. Se GitHub non risponde riprova al prossimo giro, senza disturbare.
    nonisolated func checkUpdate() {
        Task { @MainActor in
            guard !updating, updateChecked.timeIntervalSinceNow < -20 * 3600,
                  let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else { return }
            do { update = try await Updater.check(current: v); updateChecked = .now } catch { return }
            guard let u = update, UserDefaults.standard.string(forKey: "updateNotified") != u.version else { return }
            UserDefaults.standard.set(u.version, forKey: "updateNotified")
            if !isVisible() { notify("È disponibile TorrentSiummer \(u.version)", "Apri TorrentSiummer e premi Aggiorna.", nil) }
        }
    }

    func installUpdate() {
        guard let u = update, !updating, !isBusy else { return }
        updating = true
        Task {
            do {
                let app = Bundle.main.bundleURL
                try await Updater.install(u, at: app)
                while isBusy { try await Task.sleep(for: .milliseconds(300)) }   // non interrompe una ricerca iniziata nel frattempo
                try Updater.relaunchAfterExit(app)
                NSApp.terminate(nil)
            } catch {
                updating = false
                show("exclamationmark.triangle", .orange, "Aggiornamento non riuscito", [error.localizedDescription],
                     [Choice(label: "Riprova") { self.reset(); self.installUpdate() }, Choice(label: "Scarica dal sito") { NSWorkspace.shared.open(Updater.page); self.reset() }], alert: true)
            }
        }
    }
}
