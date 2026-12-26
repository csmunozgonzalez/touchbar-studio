// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import SwiftUI
import AppKit
import ApplicationServices

// MARK: - AppDelegate

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = TouchBarStore()
    var mainWindow: NSWindow?
    var statusItem: NSStatusItem?
    var activityToken: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let startHidden = CommandLine.arguments.contains("--background")
        NSApp.setActivationPolicy(startHidden ? .accessory : .regular)

        activityToken = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
            reason: "Keep TouchBar Studio responsive"
        )
        setupWakeAndUnlockObservers()
        NotificationHelper.shared.configure()
        setupMenuBar()
        store.onLanguageChanged = { [weak self] in
            self?.rebuildMenuBar()
        }
        if !startHidden { openEditorWindow() }
        store.syncLiveBar(forceRePresent: true)
        // Re-sync cleanly once ControlStrip finishes booting after login
        if NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.controlstrip").isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                Task { @MainActor in self?.store.syncLiveBar(forceRePresent: true) }
            }
        }
        // Lightweight throttled check against GitHub Releases (at most once every 12h)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            Task { @MainActor in self?.store.checkForUpdates(userInitiated: false) }
        }
        // The app stays open for days: look again while running (the 12h limit still applies)
        Timer.scheduledTimer(withTimeInterval: 6 * 60 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.store.checkForUpdates(userInitiated: false) }
        }
    }

    private func setupWakeAndUnlockObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] notif in
            guard let app = notif.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier == "com.apple.controlstrip" || app.localizedName == "ControlStrip" else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                Task { @MainActor in
                    self?.store.syncLiveBar(forceRePresent: true)
                }
            }
        }
        wsCenter.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in LiveTouchBarEngine.shared.setDisplayAsleep(true) }
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    Task { @MainActor in
                        LiveTouchBarEngine.shared.setDisplayAsleep(false)
                        self?.store.syncLiveBar(forceRePresent: true)
                    }
                }
            }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                Task { @MainActor in
                    LiveTouchBarEngine.shared.setDisplayAsleep(false)
                    self?.store.syncLiveBar(forceRePresent: true)
                }
            }
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        store.accessibilityGranted = AXIsProcessTrusted()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { openEditorWindow() }
        return true
    }

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "slider.horizontal.below.rectangle", accessibilityDescription: "TouchBar Studio")
        statusItem = item
        rebuildMenuBar()
    }

    func rebuildMenuBar() {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: L10n.t("Open TouchBar Studio Editor", "Abrir editor TouchBar Studio"), action: #selector(openEditorWindow), keyEquivalent: "o"))
        menu.addItem(NSMenuItem(title: L10n.t("Switch to Next Profile", "Cambiar al siguiente perfil"), action: #selector(nextProfile), keyEquivalent: "p"))
        menu.addItem(NSMenuItem(title: L10n.t("Enable / Pause Touch Bar", "Activar / Pausar Touch Bar"), action: #selector(toggleBar), keyEquivalent: "t"))
        menu.addItem(NSMenuItem(title: L10n.t("Check for Updates…", "Buscar actualizaciones…"), action: #selector(checkUpdatesFromMenu), keyEquivalent: "u"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L10n.t("Quit TouchBar Studio", "Salir de TouchBar Studio"), action: #selector(quitApp), keyEquivalent: "q"))
        statusItem?.menu = menu
    }

    @objc func openEditorWindow() {
        NSApp.setActivationPolicy(.regular)
        if let win = mainWindow {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let vis = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 760)
        let w = min(920, vis.width - 70)
        let h = min(650, vis.height - 50)
        let win = NSWindow(
            contentRect: NSRect(x: vis.midX - w / 2, y: vis.midY - h / 2, width: w, height: h),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        win.minSize = NSSize(width: 780, height: 540)
        win.title = "TouchBar Studio"
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.contentView = NSHostingView(rootView: ContentView(store: store))
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        mainWindow = win
    }

    @objc private func nextProfile() { store.cycleNextProfile() }

    @objc private func toggleBar() {
        store.liveBarEnabled.toggle()
        store.syncLiveBar(forceRePresent: true)
    }

    @objc private func checkUpdatesFromMenu() {
        openEditorWindow()
        store.selectedTab = 3
        store.checkForUpdates(userInitiated: true)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !store.flushPendingChanges() else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = L10n.t("Changes could not be saved", "No se pudieron guardar los cambios")
        alert.informativeText = store.persistenceError ?? ""
        alert.addButton(withTitle: L10n.t("Return to editor", "Volver al editor"))
        alert.addButton(withTitle: L10n.t("Quit without saving", "Salir sin guardar"))
        if alert.runModal() == .alertSecondButtonReturn { return .terminateNow }
        openEditorWindow()
        return .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        LiveTouchBarEngine.shared.dismiss()
        store.stopCaffeine()
    }
}

@main
struct TouchBarStudioMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
