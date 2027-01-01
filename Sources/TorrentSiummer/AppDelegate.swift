import AppKit
import TorrentSiummerCore
import ServiceManagement
import SwiftUI
import UserNotifications

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate, UNUserNotificationCenterDelegate {
    let model = Model()
    var panel: Panel!, status: NSStatusItem!, setup: NSWindow?, keys: Any?
    let hotKey = HotKey(), cleaner = Cleaner()

    func applicationDidFinishLaunching(_ n: Notification) {
        panel = Panel(contentRect: NSRect(x: 0, y: 0, width: 620, height: 120), styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        panel.title = "TorrentSiummer"; panel.hasShadow = true
        panel.level = .floating; panel.isMovableByWindowBackground = true; panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.delegate = self
        let host = NSHostingController(rootView: MainView(model: model))
        host.sizingOptions = [.preferredContentSize]
        panel.contentViewController = host

        model.isVisible = { [weak self] in self?.panel.isVisible ?? false }
        model.close = { [weak self] in self?.panel.orderOut(nil) }
        model.notify = { [model] title, body, id in
            let c = UNMutableNotificationContent(); c.title = title; c.body = body; c.sound = .default
            if let id { c.categoryIdentifier = model.isFake(id) ? "falso" : "disponibile"; c.userInfo = ["id": id.uuidString] }
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
        }
        model.askNotifications = { [weak self] in self?.askNotifications() }
        model.openNotificationSettings = { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=it.torrentsiummer.app")!) }
        model.library = { [cleaner] in cleaner.library }
        model.chooseFolder = { [cleaner] in NSApp.activate(ignoringOtherApps: true); cleaner.choose() }
        model.openAutomationSettings = { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!) }
        let nc = UNUserNotificationCenter.current(); nc.delegate = self
        nc.setNotificationCategories([UNNotificationCategory(identifier: "disponibile", actions: [UNNotificationAction(identifier: "scarica", title: "Scarica")], intentIdentifiers: []),
                                      UNNotificationCategory(identifier: "falso", actions: [UNNotificationAction(identifier: "cerca", title: "Cerca un'altra versione")], intentIdentifiers: [])])

        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "sparkle.magnifyingglass", accessibilityDescription: "TorrentSiummer")
        let menu = NSMenu(); menu.delegate = self; status.menu = menu

        // Mai visibile (l'app sta nella barra dei menu), ma senza questo menu ⌘V e simili non arrivano al campo.
        let edit = NSMenu(title: "Modifica")
        edit.addItem(withTitle: "Annulla", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Taglia", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copia", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Incolla", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Seleziona tutto", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let main = NSMenu(), item = NSMenuItem(); item.submenu = edit; main.addItem(NSMenuItem()); main.addItem(item)
        NSApp.mainMenu = main

        hotKey.pressed = { [weak self] in self?.toggle() }
        hotKey.start()
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, self.panel.isVisible, e.window === self.panel else { return e }
            return self.model.handleKey(e.keyCode) ? nil : e
        }
        // Serve residente perché la scorciatoia funzioni; si disattiva dal menu.
        if !UserDefaults.standard.bool(forKey: "loginSet") { try? SMAppService.mainApp.register(); UserDefaults.standard.set(true, forKey: "loginSet") }
        Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [model] _ in model.checkWatches(); model.checkUpdate() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [model] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) { model.checkWatches(); model.checkUpdate() }
        }
        QBittorrent.restoreWindowState()
        cleaner.start()
        Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [cleaner] _ in MainActor.assumeIsolated { cleaner.closeIfFinished() } }.tolerance = 2
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [cleaner] n in
            let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if a?.executableURL?.lastPathComponent == "qbittorrent" { MainActor.assumeIsolated { cleaner.qBittorrentStarted() } }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [cleaner] n in
            let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if a?.executableURL?.lastPathComponent == "qbittorrent" { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { QBittorrent.restoreWindowState(); cleaner.prepare() } }
        }
        if UserDefaults.standard.bool(forKey: "setupDone") { askNotifications() }
        model.checkWatches(); model.checkUpdate(); model.checkFiles()
        // All'avvio del Mac resta in silenzio nella barra dei menu.
        let e = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = e?.eventID == kAEOpenApplication && e?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !UserDefaults.standard.bool(forKey: "setupDone") || (!atLogin && !Setup.check().ready) { showSetup() } else if !atLogin { show() }
    }

    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows f: Bool) -> Bool { show(); return false }

    func showSetup() {
        panel.orderOut(nil)
        if setup == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SetupView(hotKey: hotKey, cleaner: cleaner) { [weak self] in
                UserDefaults.standard.set(true, forKey: "setupDone")
                self?.setup?.close(); self?.show(); self?.askNotifications()
            }))
            w.title = "TorrentSiummer"; w.styleMask = [.titled, .closable]; w.isReleasedWhenClosed = false; w.delegate = self; w.center()
            setup = w
        }
        NSApp.activate(ignoringOtherApps: true); setup?.makeKeyAndOrderFront(nil)
    }
    // Ricreata a ogni apertura, così da chiusa non continua a controllare.
    func windowWillClose(_ n: Notification) { if n.object as? NSWindow === setup { setup = nil } }

    func toggle() { panel.isVisible && panel.isKeyWindow ? panel.orderOut(nil) : show() }
    func show() {
        model.opened()
        if !panel.isVisible, let s = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main {
            panel.setFrameTopLeftPoint(NSPoint(x: s.visibleFrame.midX - 310, y: s.visibleFrame.maxY - s.visibleFrame.height * 0.2))
        }
        panel.makeKeyAndOrderFront(nil)
    }

    // MARK: Menu

    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        func add(_ t: String, _ a: Selector?, _ o: Any? = nil) { let i = NSMenuItem(title: t, action: a, keyEquivalent: ""); i.target = self; i.representedObject = o; m.addItem(i) }
        add("Apri TorrentSiummer   (\(hotKey.current.label))", #selector(openIt))
        m.addItem(.separator())
        if model.watches.isEmpty { add("Nessun titolo in attesa", nil) }
        for w in model.watches {
            let i = NSMenuItem(title: (w.available ? "● " : "") + w.request.label, action: nil, keyEquivalent: "")
            let sub = NSMenu()
            let d = NSMenuItem(title: w.available ? "Scarica ora" : "Cerca ora", action: #selector(runWatch(_:)), keyEquivalent: ""); d.target = self; d.representedObject = w.id
            let r = NSMenuItem(title: "Non avvisarmi più", action: #selector(dropWatch(_:)), keyEquivalent: ""); r.target = self; r.representedObject = w.id
            sub.addItem(d); sub.addItem(r); i.submenu = sub; m.addItem(i)
        }
        m.addItem(.separator())
        if model.updating { add("Aggiornamento in corso…", nil) }
        else if let u = model.update { add("Aggiorna alla \(u.version)…", model.isBusy ? nil : #selector(installUpdate)) }
        add("Configurazione…", #selector(openSetup))
        add("Avvia al login", #selector(toggleLogin)); m.items.last!.state = SMAppService.mainApp.status == .enabled ? .on : .off
        add("Esci", #selector(quit))
    }
    @objc func openIt() { show() }
    @objc func openSetup() { showSetup() }
    @objc func installUpdate() { model.installUpdate() }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func toggleLogin() { let s = SMAppService.mainApp; do { if s.status == .enabled { try s.unregister() } else { try s.register() } } catch { NSSound.beep() } }
    @objc func runWatch(_ i: NSMenuItem) { if let id = i.representedObject as? UUID { show(); model.runWatch(id) } }
    @objc func dropWatch(_ i: NSMenuItem) { if let id = i.representedObject as? UUID { model.removeWatch(id) } }

    // MARK: Notifiche

    /// macOS chiede il permesso solo la prima volta; poi risponde con la scelta già fatta.
    /// Va chiesto a ogni avvio: i titoli in attesa possono arrivare da un'altra installazione, e senza permesso gli avvisi si perdono in silenzio.
    func askNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { [model] ok, _ in
            DispatchQueue.main.async { model.notificationsOff = !ok }
        }
    }

    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let id = (r.notification.request.content.userInfo["id"] as? String).flatMap(UUID.init)
        DispatchQueue.main.async { if let id { self.show(); self.model.runWatch(id) } else { self.show() }; done() }
    }
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler h: @escaping (UNNotificationPresentationOptions) -> Void) { h([.banner, .sound]) }
}
