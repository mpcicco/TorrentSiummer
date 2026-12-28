import AppKit
import TorrentSiummerCore
import SwiftUI
import UserNotifications

struct Watch: Codable, Identifiable { var id: UUID { request.id }; var request: Request; var available = false }

struct Choice: Identifiable { let id = UUID(); let label: String; let run: @MainActor () -> Void }

@MainActor final class Model: ObservableObject {
    enum Phase { case typing, searching(String), message(icon: String, color: Color, title: String, lines: [String], choices: [Choice]) }

    @Published var text = "" { didSet { if text != oldValue { suggest() } } }
    @Published var mode = Mode.quality   // a ogni apertura si riparte da qui
    @Published private(set) var freeSpace = QBittorrent.freeSpace()
    @Published var suggestions: [Title] = []
    @Published var selected = 0
    @Published var selectedChoice = 0
    @Published var phase: Phase = .typing { didSet { selectedChoice = 0 } }
    @Published var hint: String?
    @Published var focusTick = 0
    @Published private(set) var watches: [Watch] = []

    var isVisible: () -> Bool = { true }, close: () -> Void = {}, notify: (String, String, UUID?) -> Void = { _, _, _ in }
    private var suggestTask: Task<Void, Never>?, job: Task<Void, Never>?, enterPending = false
    private let watchFile = Paths.data.appending(path: "attesa.json")

    nonisolated init() { Task { @MainActor in self.watches = (try? JSONDecoder().decode([Watch].self, from: Data(contentsOf: self.watchFile))) ?? [] } }

    func opened() {
        focusTick += 1
        freeSpace = QBittorrent.freeSpace()
        if !isVisible(), !isBusy { reset(); mode = .quality }
    }
    private var isBusy: Bool { if case .searching = phase { return true }; return false }
    func reset() { job?.cancel(); phase = .typing; text = ""; suggestions = []; hint = nil }

    // MARK: Digitazione

    private func suggest() {
        suggestTask?.cancel(); selected = 0; hint = nil; enterPending = false
        if case .message = phase { phase = .typing }
        let q = Query(text)
        guard q.title.count >= 2 else { suggestions = []; return }
        suggestTask = Task {
            try? await Task.sleep(for: .milliseconds(220))
            if Task.isCancelled { return }
            do {
                let r = try await Catalog.search(q)
                if Task.isCancelled { return }
                suggestions = Array(r.prefix(4))
                hint = r.isEmpty ? "Nessun titolo con questo nome" : nil
            } catch { if !Task.isCancelled { suggestions = []; hint = "Catalogo non raggiungibile, controlla la connessione" } }
            if enterPending { enterPending = false; submit() }
        }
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
        guard case .typing = phase else { return k == 48 || k == 36 }
        switch k {
        case 48: mode = mode == .speed ? .quality : .speed; return true
        case 125: selected = min(max(0, suggestions.count - 1), selected + 1); return true
        case 126: selected = max(0, selected - 1); return true
        case 36, 76: suggestions.isEmpty ? (enterPending = hint == nil) : submit(); return true
        default: return false
        }
    }

    func submit() {
        guard suggestions.indices.contains(selected) else { return }
        let q = Query(text), t = suggestions[selected]
        if t.isSeries, q.wanted == .unspecified { return askSeason(t, q) }
        start(Request(title: t, wanted: q.wanted, mode: mode, language: q.language, subsIta: q.subsIta))
    }

    private func askSeason(_ t: Title, _ q: Query) {
        phase = .searching("Leggo le stagioni di \(t.name)")
        job = Task {
            let d = (try? await Catalog.details(t)) ?? t
            if Task.isCancelled { return }
            guard !d.seasons.isEmpty else { return show("exclamationmark.circle", .orange, "Stagioni sconosciute", ["Scrivila tu, per esempio “\(t.name) s1”."]) }
            func go(_ l: String, _ w: Wanted) -> Choice { Choice(label: l) { [self] in start(Request(title: d, wanted: w, mode: mode, language: q.language, subsIta: q.subsIta)) } }
            show("rectangle.stack", .accentColor, "Quale stagione di \(t.name)?", [], d.seasons.reversed().map { go("\($0)", .seasons([$0])) } + (d.seasons.count > 1 ? [go("Tutte", .allSeasons)] : []))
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
        switch f.outcome() {
        case .found(let p): checkSpace(p, f)
        case .fewSeeds(let p):
            show("tortoise", .orange, "C'è, ma con pochi seed", describe(p) + ["Sotto il minimo di \(f.request.mode.minSeeds) seed: può essere lento o non finire."],
                 [Choice(label: "Scarica comunque") { self.checkSpace(p, f) }, watchChoice(f.request)], alert: true)
        case .onlyCam:
            show("video.slash", .red, "Non ho trovato nulla di decente", ["Di \(f.request.label) girano solo versioni registrate al cinema."], [watchChoice(f.request)], alert: true)
        case .nothing:
            show("magnifyingglass", .secondary, "Non ho trovato nulla", ["Nessuna versione di \(f.request.label) almeno in 1080p\(f.request.language == nil ? " in lingua originale" : " nella lingua richiesta")."], [watchChoice(f.request)], alert: true)
        }
    }

    private func checkSpace(_ p: Plan, _ f: Finder.Found) {
        let free = QBittorrent.freeSpace()
        guard p.totalSize + QBittorrent.reserve > free else { return download(p, f.request) }
        var c: [Choice] = []
        // Con più torrent il limite per ciascuno è la quota media.
        let cap = (free - QBittorrent.reserve) / Int64(max(1, p.releases.count))
        if cap > 0, case .found(let small) = f.outcome(maxSize: cap), small.totalSize + QBittorrent.reserve <= free, small.releases.count >= p.releases.count || small.notes.isEmpty {
            c.append(Choice(label: "Versione da \(formatSize(small.totalSize))") { self.download(small, f.request) })
        }
        c.append(Choice(label: "Annulla") { self.reset() })
        c.append(Choice(label: "Scarica comunque") { self.download(p, f.request) })
        show("externaldrive.badge.exclamationmark", .orange, "Spazio insufficiente", describe(p) + ["Servono \(formatSize(p.totalSize)), ne hai liberi \(formatSize(free))."], c, alert: true)
    }

    private func download(_ p: Plan, _ r: Request) {
        phase = .searching("Invio a qBittorrent")
        job = Task {
            do {
                try await QBittorrent.add(p.releases)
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

    // MARK: Avvisi

    private func watchChoice(_ r: Request) -> Choice {
        Choice(label: "Avvisami quando esce") { [self] in
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
            if !watches.contains(where: { $0.request.title.id == r.title.id && $0.request.wanted == r.wanted }) { watches.append(Watch(request: r)); saveWatches() }
            show("bell.badge", .accentColor, "Ti avviso io", ["Controllo ogni 6 ore se \(r.label) esce in buona qualità."])
        }
    }
    func removeWatch(_ id: UUID) { watches.removeAll { $0.id == id }; saveWatches() }
    func runWatch(_ id: UUID) { if let w = watches.first(where: { $0.id == id }) { start(w.request) } }
    private func saveWatches() { try? JSONEncoder().encode(watches).write(to: watchFile, options: .atomic) }

    nonisolated func checkWatches() {
        Task { @MainActor in
            for w in watches where !w.available {
                guard let f = try? await Finder.find(w.request), case .found(let p) = f.outcome(), let i = watches.firstIndex(where: { $0.id == w.id }) else { continue }
                watches[i].available = true; saveWatches()
                notify("È uscito: \(w.request.label)", describe(p).dropFirst(p.releases.count == 1 ? 1 : 0).first ?? "", w.id)
            }
        }
    }
}
