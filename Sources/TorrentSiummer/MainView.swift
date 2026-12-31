import TorrentSiummerCore
import SwiftUI

struct MainView: View {
    @ObservedObject var model: Model
    @FocusState private var focused: Bool
    @State private var overSpace = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.title2).foregroundStyle(.secondary)
                TextField("Film o serie, es. the bear s2", text: $model.text)
                    .textFieldStyle(.plain).font(.system(size: 22)).focused($focused).disabled(isSearching || model.deleting)
                Text("Focus").font(.callout).foregroundStyle(.secondary).fixedSize().padding(.trailing, -4).accessibilityHidden(true)
                Picker("Focus", selection: $model.mode) { ForEach(Mode.allCases, id: \.self) { Text($0.label).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden().fixedSize().disabled(isSearching).help("Tab per cambiare")
            }
            .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, tags.isEmpty ? 16 : 10)
            if !tags.isEmpty { understood }
            content
            Divider()
            HStack {
                if model.updating { updatePill }
                else if model.update != nil, case .typing = model.phase, model.text.isEmpty { updatePill }
                else if case .typing = model.phase, !model.suggestions.isEmpty {
                    if model.selected != nil { Text("↩ scarica    ↑↓ scegli    ⇥ velocità o qualità") }
                    else { Text("↑↓ scegli un titolo").foregroundStyle(model.pickNeeded ? Color.orange : .secondary).fontWeight(model.pickNeeded ? .semibold : .regular) + Text("    ⇥ velocità o qualità") }
                }
                if case .watching = model.phase, !model.watches.isEmpty { Text(model.notificationsOff ? "Controllo da solo ogni 6 ore" : "Controllo da solo ogni 6 ore e ti avviso") }
                Spacer()
                if isCleaning, !model.entries.isEmpty { Text("↑↓ scorri    spazio scegli") }
                space
                Divider().frame(height: 16).padding(.horizontal, 6)
                bell
            }
            .font(.caption).foregroundStyle(.secondary).padding(.leading, 18).padding(.trailing, 12).padding(.vertical, 5)
        }
        .frame(width: 620)
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.12)))
        .onAppear { focused = true }
        .onChange(of: model.focusTick) { focused = true }
    }

    private var updatePill: some View {
        Button { model.installUpdate() } label: {
            HStack(spacing: 5) {
                if model.updating { ProgressView().controlSize(.mini) } else { Image(systemName: "arrow.down.to.line") }
                Text(model.updating ? "Aggiorno…" : "Aggiorna")
            }
            .font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.accentColor)
            .padding(.leading, 8).padding(.trailing, 11).frame(height: 24)
            .background(Color.accentColor.opacity(0.2), in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.plain).allowsHitTesting(!model.updating).padding(.leading, -6)
        .help(model.update.map { "Scarica TorrentSiummer \($0.version) e lo riapre" } ?? "")
    }

    /// Lo spazio libero: premuto, apre l'elenco di ciò che si può eliminare.
    private var space: some View {
        let low = model.freeSpace < 20_000_000_000
        return Button { model.toggleCleaning() } label: {
            HStack(spacing: 5) {
                Label("\(formatSize(model.freeSpace)) liberi", systemImage: "internaldrive")
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).rotationEffect(.degrees(isCleaning ? 180 : 0)).opacity(0.7).accessibilityHidden(true)
            }
                .foregroundStyle(isCleaning ? Color.accentColor : low ? .orange : overSpace ? .primary : .secondary)
                .padding(.horizontal, 8).frame(height: 24)
                .background(isCleaning ? Color.accentColor.opacity(0.16) : .primary.opacity(overSpace ? 0.16 : 0.08), in: .rect(cornerRadius: 7))
                .contentShape(.rect)
        }.buttonStyle(.plain).onHover { overSpace = $0 }.disabled(isSearching || model.deleting).help("Libera spazio: scegli cosa eliminare").padding(.trailing, -4)
    }

    /// Apre e chiude l'elenco dei titoli in attesa; il pallino verde dice che qualcosa è uscito.
    private var bell: some View {
        let ready = model.watches.filter(\.available).count, open = isWatching
        let label = model.watches.isEmpty ? "Titoli in attesa" : "Titoli in attesa: \(model.watches.count)" + (ready > 0 ? ", disponibili: \(ready)" : "")
        return Button { model.toggleWatches() } label: {
            Image(systemName: open ? "bell.fill" : "bell").font(.system(size: 13)).foregroundStyle(open ? Color.accentColor : .secondary)
                .frame(width: 26, height: 24)
                .background(open ? Color.accentColor.opacity(0.16) : .clear, in: .rect(cornerRadius: 7))
                .overlay(alignment: .topTrailing) { if ready > 0 { Circle().fill(.green).frame(width: 7, height: 7).offset(x: -4, y: 3) } }
                .contentShape(.rect)
        }.buttonStyle(.plain).disabled(isSearching || model.deleting).help(label).accessibilityLabel(label)
    }

    private var isWatching: Bool { if case .watching = model.phase { return true }; return false }
    private var isCleaning: Bool { if case .cleaning = model.phase { return true }; return false }
    private var isSearching: Bool { if case .searching = model.phase { return true }; return false }

    private var tags: [Query.Tag] { if case .typing = model.phase { return Query(model.text).tags(deduced: model.deduced) }; return [] }

    /// Cosa ha capito di quello che scrivi: in evidenza ciò che hai chiesto, in grigio il valore normale.
    private var understood: some View {
        HStack(spacing: 6) {
            ForEach(tags, id: \.text) { t in
                Label(t.text, systemImage: t.icon).font(.caption.weight(t.asked ? .semibold : .regular)).lineLimit(1)
                    .foregroundStyle(t.asked ? Color.accentColor : .secondary)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(t.asked ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06), in: .capsule)
            }
        }.padding(.horizontal, 18).padding(.bottom, 12)
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .typing:
            if !model.suggestions.isEmpty {
                Divider()
                VStack(spacing: 2) { ForEach(Array(model.suggestions.enumerated()), id: \.element.id) { i, t in row(i, t) } }.padding(8)
            } else if let h = model.hint {
                Divider(); Text(h).foregroundStyle(.secondary).padding(18)
            }
        case .watching:
            Divider()
            watchList
        case .cleaning:
            Divider()
            cleanList
        case .searching(let s):
            Divider()
            HStack(spacing: 12) {
                ProgressView().controlSize(.small); Text(s).lineLimit(1); Spacer()
                Button("Annulla") { model.reset() }
            }.padding(18)
        case .message(let icon, let color, let title, let lines, let choices):
            Divider()
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: icon).font(.title).foregroundStyle(color).frame(width: 32)
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.headline)
                    ForEach(lines, id: \.self) { Text($0).font(.callout).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
                    if !choices.isEmpty {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: choices.count > 4 ? 60 : 160), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
                            ForEach(Array(choices.enumerated()), id: \.element.id) { i, c in
                                Button(action: { c.run() }) { Text(c.label).lineLimit(1).frame(maxWidth: .infinity).padding(.vertical, 6)
                                    .background(i == model.selectedChoice ? Color.accentColor : Color.primary.opacity(0.08), in: .rect(cornerRadius: 7))
                                    .foregroundStyle(i == model.selectedChoice ? Color.white : .primary) }.buttonStyle(.plain)
                            }
                        }.padding(.top, 6)
                    }
                }
                Spacer(minLength: 0)
            }.padding(18)
        }
    }

    @ViewBuilder private var watchList: some View {
        if model.notificationsOff {
            HStack(spacing: 8) {
                Image(systemName: "bell.slash.fill").foregroundStyle(.orange)
                Text("Notifiche disattivate: non posso avvisarti").font(.callout)
                Spacer()
                Button("Attiva…") { model.openNotificationSettings() }.controlSize(.small)
            }.padding(.horizontal, 18).padding(.vertical, 10)
            Divider()
        }
        if model.watches.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Nessun titolo in attesa").font(.headline)
                Text("Quando un titolo non è ancora uscito in buona qualità, scegli “Avvisami quando esce”: lo ritrovi qui.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(18)
        } else {
            HStack {
                Text("Titoli in attesa").font(.headline)
                Spacer()
                Button("Controlla ora") { model.checkWatches(all: true) }.controlSize(.small).disabled(model.checking != nil)
            }.padding(.horizontal, 18).padding(.top, 12)
            let rows = VStack(spacing: 2) { ForEach(Array(model.watches.enumerated()), id: \.element.id) { i, w in watchRow(i, w) } }.padding(8)
            if model.watches.count > 6 {
                ScrollViewReader { s in
                    ScrollView { rows }.frame(height: 360)
                        .onChange(of: model.selectedWatch) { _, i in if model.watches.indices.contains(i) { s.scrollTo(model.watches[i].id) } }
                }
            } else { rows }
        }
    }

    // MARK: Pulizia

    @ViewBuilder private var cleanList: some View {
        switch model.folder {
        case .none: cleanNote("Scegli la cartella dei tuoi film e serie", "Qui compare cosa puoi eliminare per liberare spazio.", "Scegli…")
        case .missing: cleanNote("La cartella non si trova", "Se è su un disco esterno, collegalo.", "Cambia cartella…")
        case .loading: HStack(spacing: 12) { ProgressView().controlSize(.small); Text("Guardo cosa c'è nella cartella"); Spacer() }.padding(18)
        case .ready(let all) where all.isEmpty: cleanNote("Niente da eliminare", "Nella cartella non ci sono film o serie.", nil)
        case .ready(let all):
            let rows = VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(all.enumerated()), id: \.element.id) { i, e in
                    if e.isSeries, i == 0 || all[i - 1].title != e.title { showHeader(all.filter { $0.isSeries && $0.title == e.title }) }
                    if !e.isSeries, i == 0 || all[i - 1].isSeries { Text("Film").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 10).padding(.top, i == 0 ? 4 : 12).padding(.bottom, 2) }
                    cleanRow(i, e)
                }
            }.padding(8)
            VStack(alignment: .leading, spacing: 2) {
                Text("Scegli cosa eliminare").font(.headline)
                Text("Seleziona i film e le stagioni che non ti servono più.").font(.callout).foregroundStyle(.secondary)
            }.padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 4)
            // Oltre una certa altezza scorre: i pulsanti restano sempre in vista.
            ScrollViewReader { s in
                ViewThatFits(in: .vertical) { rows; ScrollView { rows } }.frame(maxHeight: 380)
                    .onChange(of: model.selectedEntry) { _, i in if all.indices.contains(i) { s.scrollTo(all[i].id) } }
            }.disabled(model.deleting)
            Divider()
            cleanFooter
        }
    }

    private func cleanNote(_ title: String, _ text: String, _ button: String?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 6) { Text(title).font(.headline); Text(text).font(.callout).foregroundStyle(.secondary) }
            Spacer()
            if let button { Button(button) { model.pickFolder() } }
        }.padding(18)
    }

    private func showHeader(_ seasons: [Shelf.Entry]) -> some View {
        HStack {
            Text(seasons[0].title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
            Spacer()
            if seasons.count > 1 {
                Button(seasons.allSatisfy { model.marked.contains($0.id) } ? "Nessuna" : "Tutte le stagioni") { model.mark(seasons) }.controlSize(.small)
            }
        }.padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 2)
    }

    private func cleanRow(_ i: Int, _ e: Shelf.Entry) -> some View {
        let on = model.marked.contains(e.id), unit = e.isSeries ? (e.videos == 1 ? "episodio" : "episodi") : "video"
        let detail = [e.isSeries || e.videos > 1 ? "\(e.videos) \(unit)" : "", e.quality, e.downloading ? "in download" : ""].filter { !$0.isEmpty }.joined(separator: "  ·  ")
        return Button { model.selectedEntry = i; model.mark([e]) } label: {
            HStack(spacing: 10) {
                Image(systemName: on ? "checkmark.square.fill" : "square").font(.system(size: 15)).foregroundStyle(on ? Color.accentColor : .secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(e.label).lineLimit(1)
                    if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(e.downloading ? Color.orange : .secondary).lineLimit(1) }
                }
                Spacer(minLength: 8)
                Text(formatSize(e.size)).monospacedDigit().foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10).padding(.vertical, 6).contentShape(.rect)
            .background(i == model.selectedEntry ? Color.accentColor.opacity(0.16) : .clear, in: .rect(cornerRadius: 8))
        }.buttonStyle(.plain).id(e.id).accessibilityAddTraits(on ? .isSelected : [])
    }

    private var cleanFooter: some View {
        let chosen = model.markedEntries
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Toggle("Svuota anche il Cestino", isOn: $model.emptyTrash).toggleStyle(.checkbox)
                Text(model.emptyTrash ? "Tutto il Cestino, anche ciò che c'era già. Non si può annullare." : "Lo spazio si libera solo quando svuoti il Cestino.")
                    .font(.caption).foregroundStyle(model.emptyTrash ? Color.orange : .secondary).padding(.leading, 20)
            }
            Spacer(minLength: 8)
            if model.deleting { ProgressView().controlSize(.small) }
            Button(role: .destructive) { model.deleteMarked() } label: {
                Text(model.deleting ? "Elimino…" : chosen.isEmpty ? "Elimina" : "Elimina \(formatSize(chosen.reduce(0) { $0 + $1.size }))")
            }.buttonStyle(.borderedProminent).tint(.red).disabled(chosen.isEmpty)
        }.padding(.horizontal, 18).padding(.vertical, 12).disabled(model.deleting)
    }

    private func watchRow(_ i: Int, _ w: Watch) -> some View {
        HStack(spacing: 12) {
            poster(w.request.title)
            VStack(alignment: .leading, spacing: 2) {
                Text(w.request.label).fontWeight(.medium).lineLimit(1)
                HStack(spacing: 5) {
                    if model.checking == w.id { ProgressView().controlSize(.mini) }
                    else if w.available { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                    Text(status(w)).lineLimit(1)
                }.font(.caption).foregroundStyle(.secondary).help(status(w))
            }
            Spacer(minLength: 8)
            if w.available { Button("Scarica") { model.runWatch(w.id) }.buttonStyle(.borderedProminent).controlSize(.small) }
            else { Button("Cerca") { model.runWatch(w.id) }.controlSize(.small) }
            Button { model.removeWatch(w.id) } label: { Image(systemName: "xmark").font(.caption).foregroundStyle(.secondary).frame(width: 22, height: 22).contentShape(.rect) }
                .buttonStyle(.plain).help("Non avvisarmi più").accessibilityLabel("Non avvisarmi più per \(w.request.label)")
        }
        .padding(6).padding(.trailing, 4)
        .background(i == model.selectedWatch ? Color.accentColor.opacity(0.22) : .clear, in: .rect(cornerRadius: 8))
    }

    private func status(_ w: Watch) -> String {
        if model.checking == w.id { return "Controllo in corso" }
        if w.available { return ["Disponibile", w.note].compactMap { $0 }.joined(separator: "  ·  ") }
        let it = Locale(identifier: "it_IT")
        var s = [w.note ?? "Non ancora controllato"]
        if !w.request.title.isSeries, let d = w.request.title.released, d > .now { s.append("esce il " + d.formatted(.dateTime.day().month(.wide).year().locale(it))) }
        if let c = w.checked { s.append("controllato " + (c.timeIntervalSinceNow > -60 ? "adesso" : c.formatted(.relative(presentation: .numeric).locale(it)))) }
        return s.joined(separator: "  ·  ")
    }

    private func poster(_ t: Title) -> some View {
        AsyncImage(url: t.poster.flatMap(URL.init)) { $0.resizable().scaledToFill() } placeholder: { Color.primary.opacity(0.08) }
            .frame(width: 30, height: 44).clipShape(.rect(cornerRadius: 4))
    }

    private func row(_ i: Int, _ t: Title) -> some View {
        Button { model.selected = i; model.submit() } label: {
            HStack(spacing: 12) {
                poster(t)
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.shown).fontWeight(.medium).lineLimit(1)
                    Text((t.isSeries ? "Serie" : "Film") + (t.year.map { "  ·  \($0)" } ?? "") + (t.local == nil ? "" : "  ·  \(t.name)")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
            }
            .padding(6).contentShape(.rect)
            .background(i == model.selected ? Color.accentColor.opacity(0.22) : .clear, in: .rect(cornerRadius: 8))
        }.buttonStyle(.plain)
    }
}
