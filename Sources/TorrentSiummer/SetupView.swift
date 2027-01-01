import AppKit
import Combine
import TorrentSiummerCore
import SwiftUI

/// Guida alla configurazione: controlla cosa manca e dice come rimediare.
struct SetupView: View {
    @ObservedObject var hotKey: HotKey
    @ObservedObject var cleaner: Cleaner
    let done: () -> Void
    @State private var s = Setup.check()
    @State private var test: String?
    @State private var testing = false
    private let refresh = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Configura TorrentSiummer").font(.title.bold())
                Text(s.ready ? "È tutto pronto." : "Completa i passaggi da 1 a 4 con il cerchio vuoto: si aggiornano da soli.").foregroundStyle(.secondary)
            }
            step(1, s.qBittorrent, "qBittorrent", s.qBittorrent ? "Installato." : "Scaricalo, trascinalo in Applicazioni e aprilo una volta.") {
                if !s.qBittorrent { Button("Scarica qBittorrent") { NSWorkspace.shared.open(URL(string: "https://www.qbittorrent.org/download")!) } }
            }
            step(2, s.python, "Python", s.python ? "Installato." : "Serve ai plugin di ricerca. Premi il pulsante e conferma nella finestra di macOS.") {
                if !s.python { Button("Installa Python") { Python.install() } }
            }
            step(3, s.searchEngine, "Motore di ricerca di qBittorrent", s.searchEngine ? "Attivo." : "In qBittorrent, dalla barra dei menu: Visualizza → Motore di ricerca.") {
                if !s.searchEngine, s.qBittorrent { openButton }
            }
            step(4, s.plugins > 0, "Plugin di ricerca", s.plugins > 0 ? "\(s.plugins) installati." : "In qBittorrent, scheda Ricerca: Estensioni ricerca… (in basso a destra) → Verifica aggiornamenti.") {
                if s.plugins == 0, s.searchEngine { openButton }
            }
            step(5, cleaner.status == .active, "Cartella di film e serie (facoltativo)", cleaner.text) {
                HStack {
                    if cleaner.status == .needsRestart { Button("Riavvia qBittorrent") { cleaner.restart() } }
                    if cleaner.status == .restarting { ProgressView().controlSize(.small) }
                    if cleaner.folder == nil { Button("Scegli…") { cleaner.choose() } }
                    else {
                        Menu { Button("Cambia cartella…") { cleaner.choose() }; Button("Disattiva") { cleaner.folder = nil } } label: { Image(systemName: "ellipsis") }
                            .menuIndicator(.hidden).accessibilityLabel("Altre opzioni")
                    }
                }.fixedSize().disabled(cleaner.status == .restarting)
            }
            step(6, cleaner.link == .active, "Blocco dei falsi (facoltativo)", cleaner.checkText) {
                HStack {
                    if cleaner.folder == nil, !cleaner.autoClose {
                        if cleaner.link == .needsRestart { Button("Riavvia qBittorrent") { cleaner.restart() } }
                        if cleaner.link == .restarting { ProgressView().controlSize(.small) }
                        if !cleaner.fileCheck { Button("Attiva") { cleaner.fileCheck = true } }
                        else {
                            Menu { Button("Disattiva") { cleaner.fileCheck = false } } label: { Image(systemName: "ellipsis") }
                                .menuIndicator(.hidden).accessibilityLabel("Altre opzioni")
                        }
                    }
                }.fixedSize().disabled(cleaner.link == .restarting)
            }
            step(7, cleaner.autoClose && cleaner.link == .active, "Chiusura a fine download (facoltativo)", cleaner.closeText) {
                HStack {
                    if cleaner.autoClose, cleaner.folder == nil {
                        if cleaner.link == .needsRestart { Button("Riavvia qBittorrent") { cleaner.restart() } }
                        if cleaner.link == .restarting { ProgressView().controlSize(.small) }
                    }
                    if !cleaner.autoClose { Button("Attiva") { cleaner.autoClose = true } }
                    else {
                        Menu { Button("Disattiva") { cleaner.autoClose = false } } label: { Image(systemName: "ellipsis") }
                            .menuIndicator(.hidden).accessibilityLabel("Altre opzioni")
                    }
                }.fixedSize().disabled(cleaner.link == .restarting)
            }
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Scorciatoia per aprire TorrentSiummer").fontWeight(.medium)
                    Text(hotKey.failed ? "Già usata da un'altra app: scegline un'altra." : "Funziona da qualsiasi app.").font(.callout).foregroundStyle(hotKey.failed ? Color.orange : .secondary)
                }
                Spacer()
                Button(hotKey.recording ? "Premi i tasti…" : hotKey.current.label) { hotKey.record() }.help("Clicca e premi la nuova combinazione. Esc per annullare.")
            }
            HStack {
                Button("Prova le fonti") { runTest() }.disabled(!s.ready || testing)
                if testing { ProgressView().controlSize(.small) }
                if let test { Text(test).font(.callout).foregroundStyle(.secondary) }
                Spacer()
                Button("Inizia a usare TorrentSiummer", action: done).keyboardShortcut(.defaultAction).disabled(!s.ready || hotKey.recording)
            }
        }
        .padding(24).frame(width: 560)
        .onReceive(refresh) { _ in Task { s = await Task.detached { Setup.check() }.value; await cleaner.refresh() } }
        .task { await cleaner.refresh() }
        .onDisappear { hotKey.stop() }
    }

    private var openButton: some View { Button("Apri qBittorrent") { if let u = QBittorrent.app { NSWorkspace.shared.open(u) } } }

    private func step(_ n: Int, _ ok: Bool, _ title: String, _ text: String, @ViewBuilder action: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: ok ? "checkmark.circle.fill" : "\(n).circle").font(.title2).foregroundStyle(ok ? Color.green : .secondary)
                .accessibilityLabel(ok ? "Fatto" : "Da fare")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium)
                Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            action()
        }
    }

    private func runTest() {
        testing = true; test = nil
        Task {
            let r = await Engines.shared.search(["nosferatu 1922"])
            test = r.answered.isEmpty ? "Nessuna risposta: controlla la connessione." : "Fonti che rispondono: \(r.answered.count) su \(s.plugins)."
            testing = false
        }
    }
}
