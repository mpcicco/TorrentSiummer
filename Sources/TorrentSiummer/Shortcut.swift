import AppKit
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
    var key: UInt32, modifiers: UInt32, name: String

    static let standard = Shortcut(key: UInt32(kVK_ANSI_S), modifiers: UInt32(controlKey | optionKey | cmdKey), name: "S")
    static var saved: Shortcut {
        get { UserDefaults.standard.string(forKey: "shortcut").flatMap { try? JSONDecoder().decode(Shortcut.self, from: Data($0.utf8)) } ?? standard }
        set { UserDefaults.standard.set(String(decoding: try! JSONEncoder().encode(newValue), as: UTF8.self), forKey: "shortcut") }
    }

    var label: String {
        [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")].filter { modifiers & UInt32($0.0) != 0 }.map(\.1).joined() + " " + name
    }

    init(key: UInt32, modifiers: UInt32, name: String) { self.key = key; self.modifiers = modifiers; self.name = name }

    /// nil se manca un modificatore: un tasto da solo diventerebbe inutilizzabile in tutto il Mac.
    init?(_ e: NSEvent) {
        let f = e.modifierFlags
        guard !f.isDisjoint(with: [.command, .control, .option]) else { return nil }
        var m = 0
        if f.contains(.control) { m |= controlKey }; if f.contains(.option) { m |= optionKey }
        if f.contains(.shift) { m |= shiftKey }; if f.contains(.command) { m |= cmdKey }
        let special = [kVK_DownArrow: "↓", kVK_UpArrow: "↑", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_Space: "Spazio", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫",
                       kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12"]
        let plain = e.characters(byApplyingModifiers: []) ?? ""
        guard let n = special[Int(e.keyCode)] ?? (plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : plain.uppercased()) else { return nil }
        self.init(key: UInt32(e.keyCode), modifiers: UInt32(m), name: n)
    }
}

/// La scorciatoia globale che apre TorrentSiummer.
@MainActor final class HotKey: ObservableObject {
    @Published private(set) var current = Shortcut.saved
    @Published private(set) var failed = false
    @Published private(set) var recording = false
    var pressed: () -> Void = {}
    private var ref: EventHotKeyRef?, monitor: Any?

    func start() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, p in
            let h = Unmanaged<HotKey>.fromOpaque(p!).takeUnretainedValue()
            MainActor.assumeIsolated { h.pressed() }; return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        register()
    }

    private func register() {
        unregister()
        let e = RegisterEventHotKey(current.key, current.modifiers, EventHotKeyID(signature: 0x5349554D, id: 1), GetApplicationEventTarget(), 0, &ref)
        failed = e != noErr
    }
    private func unregister() { if let ref { UnregisterEventHotKey(ref) }; ref = nil }

    /// Il prossimo tasto premuto diventa la scorciatoia; Esc annulla.
    func record() {
        guard !recording else { return stop() }
        recording = true; unregister()   // altrimenti quella attuale aprirebbe TorrentSiummer
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            if e.keyCode == UInt16(kVK_Escape) { self.stop(); return nil }
            guard let s = Shortcut(e) else { NSSound.beep(); return nil }
            self.current = s; Shortcut.saved = s; self.stop()
            return nil
        }
    }
    func stop() {
        guard recording else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil; recording = false; register()
    }
}
