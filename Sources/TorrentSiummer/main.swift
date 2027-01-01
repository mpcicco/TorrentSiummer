import AppKit
import TorrentSiummerCore

// `TorrentSiummer --cerca "the bear s2" [--qualita] [--scarica]`, o solo il titolo riconosciuto con `--titolo`: fa tutto da terminale, senza finestra.
let args = CommandLine.arguments
if let i = args.firstIndex(of: "--cerca"), i + 1 < args.count {
    let q = Query(args[i + 1]), mode: Mode = args.contains("--qualita") ? .quality : .speed
    Task {
        do {
            let t0 = Date()
            guard let hit = try await Catalog.search(q).first else { print("Titolo non riconosciuto"); exit(1) }
            let names = try? await Catalog.localNames([hit.id])[hit.id]
            let t = q.localized(hit, names), language = q.audio(for: hit, names)
            print("\(t.shown) · audio \(language ?? "originale")")
            if args.contains("--titolo") { exit(0) }
            let f = try await Finder.find(Request(title: t, wanted: q.wanted, mode: mode, language: language, subsIta: q.subsIta))
            print("\(f.request.label) · \(mode.label) · \(f.releases.count) risultati in \(Int(Date().timeIntervalSince(t0))) s")
            switch f.outcome() {
            case .found(let p), .fewSeeds(let p):
                if case .fewSeeds = f.outcome() { print("POCHI SEED") }
                for r in p.releases { print("  \(r.name) | \(r.qualityLabel) | \(formatSize(r.size)) | \(r.seeds) seed | \(r.site)") }
                (p.notes + [p.subsNote].compactMap { $0 }).forEach { print("  nota: \($0)") }
                print("  totale \(formatSize(p.totalSize)), liberi \(formatSize(QBittorrent.freeSpace()))")
                let budget = QBittorrent.freeSpace() - QBittorrent.reserve
                if p.totalSize > budget {
                    print("  SPAZIO INSUFFICIENTE, la \(mode == .speed ? "più veloce" : "migliore") che ci sta:")
                    for r in f.bestFitting(budget, insteadOf: p)?.releases ?? [] { print("  \(r.name) | \(r.qualityLabel) | \(formatSize(r.size)) | \(r.seeds) seed") }
                }
                if args.contains("--scarica") { try await QBittorrent.add(p.releases); print("  aggiunto a qBittorrent") }
            case .onlyCam: print("SOLO CAM")
            case .nothing: print("NIENTE")
            }
            exit(0)
        } catch { print("Errore: \(error.localizedDescription)"); exit(1) }
    }
    dispatchMain()
}

// `TorrentSiummer --contenuti <cartella>`: cosa proporrebbe di eliminare. Legge soltanto.
if let i = args.firstIndex(of: "--contenuti"), i + 1 < args.count {
    Task {
        for e in await Library(root: URL(fileURLWithPath: args[i + 1])).contents() ?? [] {
            print("\(e.isSeries ? e.title + " · " : "")\(e.label) | \(e.videos) video | \(e.quality) | \(formatSize(e.size))\(e.downloading ? " | in download" : "")")
        }
        exit(0)
    }
    dispatchMain()
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
