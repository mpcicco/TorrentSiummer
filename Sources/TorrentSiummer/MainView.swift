import TorrentSiummerCore
import SwiftUI

struct MainView: View {
    @ObservedObject var model: Model
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.title2).foregroundStyle(.secondary)
                TextField("Film o serie, es. the bear s2", text: $model.text)
                    .textFieldStyle(.plain).font(.system(size: 22)).focused($focused).disabled(isSearching)
                Text("Focus").font(.callout).foregroundStyle(.secondary).fixedSize().padding(.trailing, -4).accessibilityHidden(true)
                Picker("Focus", selection: $model.mode) { ForEach(Mode.allCases, id: \.self) { Text($0.label).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden().fixedSize().disabled(isSearching).help("Tab per cambiare")
            }
            .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, tags.isEmpty ? 16 : 10)
            if !tags.isEmpty { understood }
            content
            Divider()
            HStack {
                if case .typing = model.phase, !model.suggestions.isEmpty { Text("↩ scarica    ↑↓ scegli    ⇥ velocità o qualità") }
                Spacer()
                Label("\(formatSize(model.freeSpace)) liberi", systemImage: "internaldrive")
                    .foregroundStyle(model.freeSpace < 20_000_000_000 ? Color.orange : .secondary)
            }
            .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 18).padding(.vertical, 9)
        }
        .frame(width: 620)
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.12)))
        .onAppear { focused = true }
        .onChange(of: model.focusTick) { focused = true }
    }

    private var isSearching: Bool { if case .searching = model.phase { return true }; return false }

    private var tags: [Query.Tag] { if case .typing = model.phase { return Query(model.text).tags }; return [] }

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

    private func row(_ i: Int, _ t: Title) -> some View {
        Button { model.selected = i; model.submit() } label: {
            HStack(spacing: 12) {
                AsyncImage(url: t.poster.flatMap(URL.init)) { $0.resizable().scaledToFill() } placeholder: { Color.primary.opacity(0.08) }
                    .frame(width: 30, height: 44).clipShape(.rect(cornerRadius: 4))
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.name).fontWeight(.medium).lineLimit(1)
                    Text((t.isSeries ? "Serie" : "Film") + (t.year.map { "  ·  \($0)" } ?? "")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(6).contentShape(.rect)
            .background(i == model.selected ? Color.accentColor.opacity(0.22) : .clear, in: .rect(cornerRadius: 8))
        }.buttonStyle(.plain)
    }
}
