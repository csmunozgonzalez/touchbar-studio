// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ApplicationServices

// MARK: - Store

@MainActor
final class TouchBarStore: ObservableObject {
    @Published var profiles: [TouchBarProfile] = [] { didSet { actionsChanged() } }
    @Published var activeProfileIndex: Int = 0 { didSet { scheduleSave() } }
    @Published var selectedID: UUID?
    @Published var isEditingProfile: Bool = false

    @Published var rightWidgets: [RightWidgetItem] = [] { didSet { actionsChanged() } }
    @Published var selectedRightID: UUID?
    @Published var idleConfig: IdleAnimationConfig = IdleAnimationConfig() { didSet { scheduleSave() } }
    @Published var isPreviewingIdle: Bool = false
    @Published var touchBarBrightness: Double = 1.0 { didSet { scheduleSave() } }
    @Published var clockFormat: ClockFormatOption = .h24 { didSet { scheduleSave() } }
    @Published var miniApps: MiniAppsConfig = MiniAppsConfig() { didSet { scheduleSave() } }

    // Live Mini-Apps Runtime State (synced between Touch Bar & Desktop UI)
    @Published var pomoRunning: Bool = false
    @Published var pomoIsBreak: Bool = false
    @Published var pomoSecondsLeft: Int = 25 * 60
    @Published var pomoAlertFlash: Bool = false
    private var pomoFlashTicksLeft: Int = 0

    @Published var caffeineActive: Bool = false
    @Published var caffeineEndsAt: Date? = nil
    private var caffeineProcess: Process?

    @Published var stopwatchRunning: Bool = false
    @Published var stopwatchSeconds: Int = 0
    @Published var stopwatchLaps: [String] = []

    @Published private(set) var clipboard = ClipboardHistory()
    var clipboardHistory: [ClipboardEntry] { clipboard.entries }
    @Published private(set) var showClipboardChoice = false
    private var pendingPaste: Task<Void, Never>?

    @Published var newTodoText: String = ""

    @Published var weatherTemp: String = "--°"
    @Published var weatherCondition: String = L10n.t("Updating…", "Actualizando…")
    @Published var weatherLocation: String = ""
    @Published var weatherSymbol: String = "cloud.sun.fill"
    private var weatherTickCounter: Int = 0

    @Published var barTheme: TouchBarSurfaceTheme = .light { didSet { scheduleSave() } }
    @Published var keepControlStripOnRight: Bool = false { didSet { scheduleSave() } }
    @Published var showProfileSwitcher: Bool = true { didSet { scheduleSave() } }
    @Published var showLiveMic: Bool = true
    @Published var showLivePomodoro: Bool = false
    @Published var showLiveCPU: Bool = false
    @Published var showLiveMedia: Bool = false
    @Published var showSliders: Bool = true
    @Published var showLiveBattery: Bool = true
    @Published var showLiveClock: Bool = true
    @Published var liveBarEnabled: Bool = true { didSet { scheduleSave() } }
    @Published var launchAtLogin: Bool = false
    @Published var accessibilityGranted: Bool = AXIsProcessTrusted()

    @Published var appAppearance: AppAppearanceMode = .light { didSet { scheduleSave() } }
    @Published var appLanguage: AppLanguage = .system { didSet { scheduleSave() } }
    @Published var selectedTab: Int = 0
    @Published var statusMessage: String = L10n.t("TouchBar Studio ready", "TouchBar Studio listo")

    // Lightweight Native GitHub Update Checker State
    @Published var availableUpdate: AppUpdateInfo? = nil
    @Published var isCheckingUpdates: Bool = false
    @Published var lastUpdateStatusText: String? = nil

    var onLanguageChanged: (() -> Void)?

    @Published var installedApps: [String] = []
    @Published var macShortcuts: [String] = []

    var activeProfile: TouchBarProfile? {
        guard profiles.indices.contains(activeProfileIndex) else { return profiles.first }
        return profiles[activeProfileIndex]
    }

    var currentButtons: [StudioButtonItem] {
        get {
            guard profiles.indices.contains(activeProfileIndex) else { return [] }
            return profiles[activeProfileIndex].buttons
        }
        set {
            guard profiles.indices.contains(activeProfileIndex) else { return }
            profiles[activeProfileIndex].buttons = newValue
        }
    }

    private var saveWorkItem: DispatchWorkItem?
    private let files: ConfigurationStore
    private var applying = true
    private var dirty = false
    @Published private(set) var persistenceError: String?
    @Published private(set) var needsRecovery = false
    private let preferences: UserDefaults
    private let actions: ActionExecutor
    private var scope = UUID()
    private let launchAgentURL: URL = {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/com.cristian.touchbar-studio.plist")
    }()

    init(files: ConfigurationStore = ConfigurationStore(), preferences: UserDefaults = .standard,
         startServices: Bool = true) {
        self.files = files
        self.preferences = preferences
        actions = ActionExecutor(preferences: preferences)
        if startServices {
            launchAtLogin = FileManager.default.fileExists(atPath: launchAgentURL.path)
            loadInstalledApps()
            loadMacShortcuts()
        }
        loadConfig()
        if startServices {
            configureClipboard()
            refreshWeather()
        }
    }

    func loadInstalledApps() {
        var names = Set<String>()
        let dirs = [
            "/Applications", "/System/Applications", "/System/Applications/Utilities",
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path
        ]
        for dir in dirs {
            if let items = try? FileManager.default.contentsOfDirectory(atPath: dir) {
                for item in items where item.hasSuffix(".app") {
                    names.insert(String(item.dropLast(4)))
                }
            }
        }
        installedApps = names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    func loadMacShortcuts() {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        proc.arguments = ["list"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        try? proc.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        if let str = String(data: data, encoding: .utf8) {
            macShortcuts = str.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        }
    }

    private func loadConfig() {
        do {
            if let config = try files.load() {
                if files.needsMigration, config.miniApps?.clipboardHistoryEnabled == true,
                   preferences.object(forKey: ClipboardHistory.consentKey) == nil {
                    preferences.set(true, forKey: "clipboard.pendingChoice")
                }
                showClipboardChoice = preferences.bool(forKey: "clipboard.pendingChoice")
                apply(config)
                if files.needsMigration { saveConfigImmediate() }
            } else {
                apply(defaultConfiguration())
                saveConfigImmediate()
            }
        } catch {
            apply(StudioConfigV3(profiles: [TouchBarProfile(name: L10n.t("Recovery", "Recuperación"), buttons: [])],
                                 liveBarEnabled: false, rightWidgets: []))
            reportPersistenceError(error)
        }
    }

    private func defaultConfiguration() -> StudioConfigV3 {
        StudioConfigV3(profiles: [makePrimaryProfile(), makeMeetingsProfile(), makeWindowsDevProfile()])
    }

    private func reportPersistenceError(_ error: Error) {
        needsRecovery = files.blocked
        persistenceError = L10n.t("Configuration", "Configuración") + " · " + error.localizedDescription
    }

    private func apply(_ v3: StudioConfigV3) {
        applying = true
        defer { applying = false }
        saveWorkItem?.cancel()
        saveWorkItem = nil
        dirty = false
        needsRecovery = false
        persistenceError = nil
        scope = v3.authorizationScope ?? UUID()
        isEditingProfile = false
        pomoRunning = false
        pomoIsBreak = false
        profiles = v3.profiles
        activeProfileIndex = min(v3.activeProfileIndex, profiles.count - 1)
        barTheme = v3.barTheme
        keepControlStripOnRight = v3.keepControlStripOnRight
        showProfileSwitcher = v3.showProfileSwitcher
        showLiveMic = v3.showLiveMic
        showLivePomodoro = v3.showLivePomodoro
        showLiveCPU = v3.showLiveCPU
        showLiveMedia = v3.showLiveMedia
        showSliders = v3.showSliders
        showLiveBattery = v3.showLiveBattery
        showLiveClock = v3.showLiveClock
        liveBarEnabled = v3.liveBarEnabled
        appAppearance = v3.appAppearance
        appLanguage = v3.appLanguage ?? .system
        L10n.mode = appLanguage
        if let rw = v3.rightWidgets {
            rightWidgets = rw
        } else {
            rightWidgets = makeMigratedRightWidgets(
                media: v3.showLiveMedia, cpu: v3.showLiveCPU, pomo: v3.showLivePomodoro,
                mic: v3.showLiveMic, sliders: v3.showSliders,
                battery: v3.showLiveBattery, clock: v3.showLiveClock
            )
        }
        idleConfig = v3.idleConfig ?? IdleAnimationConfig()
        touchBarBrightness = max(0.15, min(1.0, v3.touchBarBrightness ?? 1.0))
        clockFormat = v3.clockFormat ?? .h24
        miniApps = v3.miniApps ?? MiniAppsConfig()
        resetDailyPomoCountIfNeeded()
        pomoSecondsLeft = max(1, miniApps.pomoWorkMinutes) * 60
        selectedID = currentButtons.first?.id
        selectedRightID = rightWidgets.first?.id
        statusMessage = L10n.t("TouchBar Studio ready", "TouchBar Studio listo")
        weatherCondition = L10n.t("Updating…", "Actualizando…")
        miniApps.clipboardHistoryEnabled = false
        onLanguageChanged?()
    }

    func makeMigratedRightWidgets(media: Bool, cpu: Bool, pomo: Bool, mic: Bool, sliders: Bool, battery: Bool, clock: Bool) -> [RightWidgetItem] {
        [
            RightWidgetItem.makeDefault(.media, enabled: media),
            RightWidgetItem.makeDefault(.cpu, enabled: cpu),
            RightWidgetItem.makeDefault(.pomodoro, enabled: pomo),
            RightWidgetItem.makeDefault(.mic, enabled: mic),
            RightWidgetItem.makeDefault(.volume, enabled: sliders),
            RightWidgetItem.makeDefault(.brightness, enabled: sliders),
            RightWidgetItem.makeDefault(.battery, enabled: battery),
            RightWidgetItem.makeDefault(.clock, enabled: clock),
            RightWidgetItem.makeDefault(.close, enabled: true)
        ]
    }

    private func makePrimaryProfile() -> TouchBarProfile {
        var btns: [StudioButtonItem] = []
        if installedApps.contains("Claude") {
            var b = StudioButtonItem(title: "Claude", color: RGBAColor(r: 1.0, g: 0.94, b: 0.88), sfSymbol: "sparkles", customIconBase64: IconHelper.appIconPNG(appNameOrPath: "Claude")?.base64EncodedString(), iconOnly: true, width: 44, kind: .app, targetValue: "Claude")
            b.rebuildScriptFromShortcut(); btns.append(b)
        }
        if installedApps.contains("Antigravity") {
            var b = StudioButtonItem(title: "Antigravity", color: RGBAColor(r: 0.88, g: 0.95, b: 1.0), sfSymbol: "wand.and.stars", customIconBase64: IconHelper.appIconPNG(appNameOrPath: "Antigravity")?.base64EncodedString(), iconOnly: true, width: 44, kind: .app, targetValue: "Antigravity")
            b.rebuildScriptFromShortcut(); btns.append(b)
        }
        let sysTitle = L10n.t("System", "Sistema")
        let sysDialogTitle = L10n.t("System Status", "Estado del Sistema")
        let openMonBtn = L10n.t("Open Monitor", "Abrir Monitor")
        let closeBtn = L10n.t("Close", "Cerrar")
        let freeRamLbl = L10n.t("Free RAM", "RAM libre")
        let battLbl = L10n.t("Battery", "Batería")
        let noIPLbl = L10n.t("No IP", "Sin IP")
        let idleLbl = L10n.t("idle", "libre")
        btns.append(StudioButtonItem(title: sysTitle, color: RGBAColor(r: 0.39, g: 0.76, b: 1.0), sfSymbol: "cpu", iconOnly: false, width: 88, kind: .customScript, script: """
#!/bin/zsh
CPU=$(top -l 1 -n 0 | awk '/CPU usage/ {print $3 " usr, " $7 " \(idleLbl)"}')
MEM=$(memory_pressure 2>/dev/null | awk -F': ' '/System-wide memory free percentage/ {print $2}')
BATT=$(pmset -g batt | awk -F'\t' 'NR==2 {print $2}')
IP=$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || echo "\(noIPLbl)")
BTN=$(osascript - "CPU: ${CPU}\n\(freeRamLbl): ${MEM}\n\(battLbl): ${BATT}\nIP: ${IP}" -e 'on run argv' -e 'set r to display dialog (item 1 of argv) with title "\(sysDialogTitle)" buttons {"\(openMonBtn)", "\(closeBtn)"} default button "\(closeBtn)" giving up after 18' -e 'return button returned of r' -e 'end run')
[ "$BTN" = "\(openMonBtn)" ] && open -a "Activity Monitor"
"""))
        btns.append(StudioButtonItem(title: "Terminal", color: RGBAColor(r: 0.49, g: 0.91, b: 0.67), sfSymbol: "terminal.fill", iconOnly: false, width: 88, kind: .app, targetValue: "Terminal"))
        btns.append(StudioButtonItem(title: L10n.t("Theme", "Tema"), color: RGBAColor(r: 1.0, g: 0.81, b: 0.44), sfSymbol: "circle.lefthalf.filled", iconOnly: true, width: 40, kind: .customScript, script: "#!/bin/zsh\nosascript -e 'tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode'\n"))
        btns.append(StudioButtonItem(title: L10n.t("Spell", "Corregir"), color: RGBAColor(r: 0.69, g: 0.66, b: 1.0), sfSymbol: "textformat.abc.dottedunderline", iconOnly: false, width: 84, kind: .customScript, script: "#builtin:autocorrect"))
        return TouchBarProfile(name: L10n.t("Main", "Principal"), sfSymbol: "sparkles", buttons: btns)
    }

    private func makeMeetingsProfile() -> TouchBarProfile {
        var btns: [StudioButtonItem] = []
        var notes = StudioButtonItem(title: L10n.t("Notes", "Notas"), color: RGBAColor(r: 1.0, g: 0.86, b: 0.48), sfSymbol: "note.text", customIconBase64: IconHelper.appIconPNG(appNameOrPath: "Notes")?.base64EncodedString(), iconOnly: false, width: 86, kind: .app, targetValue: "Notes")
        notes.rebuildScriptFromShortcut(); btns.append(notes)
        btns.append(StudioButtonItem(title: L10n.t("Capture", "Captura"), color: RGBAColor(r: 0.39, g: 0.76, b: 1.0), sfSymbol: "camera.fill", iconOnly: false, width: 88, kind: .customScript, script: "#!/bin/zsh\nopen -a Screenshot\n"))
        if macShortcuts.contains("WhatsApp") {
            var wa = StudioButtonItem(title: "WhatsApp", color: RGBAColor(r: 0.49, g: 0.91, b: 0.67), sfSymbol: "bolt.fill", iconOnly: false, width: 96, kind: .macShortcut, targetValue: "WhatsApp")
            wa.rebuildScriptFromShortcut(); btns.append(wa)
        }
        btns.append(StudioButtonItem(title: L10n.t("Lock", "Bloquear"), color: RGBAColor(r: 1.0, g: 0.54, b: 0.50), sfSymbol: "lock.fill", iconOnly: false, width: 88, kind: .customScript, script: "#builtin:lock"))
        return TouchBarProfile(name: L10n.t("Meetings", "Reuniones"), sfSymbol: "video.fill", buttons: btns)
    }

    private func makeWindowsDevProfile() -> TouchBarProfile {
        var left = StudioButtonItem(title: L10n.t("Left", "Izq"), color: RGBAColor(r: 0.39, g: 0.76, b: 1.0), sfSymbol: "rectangle.lefthalf.filled", iconOnly: false, width: 64, kind: .windowAction, targetValue: WindowSnapAction.leftHalf.rawValue)
        left.rebuildScriptFromShortcut()
        var right = StudioButtonItem(title: L10n.t("Right", "Der"), color: RGBAColor(r: 0.69, g: 0.66, b: 1.0), sfSymbol: "rectangle.righthalf.filled", iconOnly: false, width: 64, kind: .windowAction, targetValue: WindowSnapAction.rightHalf.rawValue)
        right.rebuildScriptFromShortcut()
        var maxW = StudioButtonItem(title: "Max", color: RGBAColor(r: 0.49, g: 0.91, b: 0.67), sfSymbol: "rectangle.fill", iconOnly: false, width: 64, kind: .windowAction, targetValue: WindowSnapAction.maximize.rawValue)
        maxW.rebuildScriptFromShortcut()
        var center = StudioButtonItem(title: L10n.t("Center", "Centro"), color: RGBAColor(r: 1.0, g: 0.81, b: 0.44), sfSymbol: "rectangle.center.inset.filled", iconOnly: false, width: 76, kind: .windowAction, targetValue: WindowSnapAction.center.rawValue)
        center.rebuildScriptFromShortcut()
        let ipBtn = StudioButtonItem(title: L10n.t("Copy IP", "Copiar IP"), color: RGBAColor(r: 0.96, g: 0.96, b: 0.98), sfSymbol: "network", iconOnly: false, width: 92, kind: .customScript, script: "#builtin:copyip")
        return TouchBarProfile(name: L10n.t("Windows", "Ventanas"), sfSymbol: "macwindow.on.rectangle", buttons: [left, right, maxW, center, ipBtn])
    }

    func setLanguage(_ lang: AppLanguage) {
        L10n.mode = lang
        appLanguage = lang
        if weatherCondition == "Actualizando…" || weatherCondition == "Updating…" {
            weatherCondition = L10n.t("Updating…", "Actualizando…")
        }
        onLanguageChanged?()
        saveConfigImmediate()
        LiveTouchBarEngine.shared.sync(from: self, forceRePresent: true)
        statusMessage = L10n.t("Language: \(lang.displayName)", "Idioma: \(lang.displayName)")
    }

    func cycleNextProfile() {
        guard !profiles.isEmpty else { return }
        activeProfileIndex = (activeProfileIndex + 1) % profiles.count
        selectedID = currentButtons.first?.id
        syncLiveBar(forceRePresent: true)
        statusMessage = L10n.t("Active profile: \(activeProfile?.name ?? "")", "Perfil activo: \(activeProfile?.name ?? "")")
    }

    func selectProfile(_ idx: Int) {
        guard profiles.indices.contains(idx) else { return }
        activeProfileIndex = idx
        selectedID = currentButtons.first?.id
        syncLiveBar(forceRePresent: true)
        statusMessage = L10n.t("Active profile: \(profiles[idx].name)", "Perfil activo: \(profiles[idx].name)")
    }

    func addProfile() {
        let p = TouchBarProfile(name: L10n.t("Profile \(profiles.count + 1)", "Perfil \(profiles.count + 1)"), sfSymbol: "star.fill", buttons: [])
        profiles.append(p)
        activeProfileIndex = profiles.count - 1
        selectedID = nil
        isEditingProfile = true
        selectedTab = 0
        syncLiveBar(forceRePresent: true)
    }

    func duplicateActiveProfile() {
        guard let cur = activeProfile else { return }
        let clonedButtons = cur.buttons.map { b -> StudioButtonItem in
            var copy = b
            copy.id = UUID()
            return copy
        }
        let dup = TouchBarProfile(
            name: "\(cur.name) 2",
            sfSymbol: cur.sfSymbol,
            buttons: clonedButtons,
            customIconBase64: cur.customIconBase64,
            useCustomColor: cur.useCustomColor,
            color: cur.color,
            iconOnly: cur.iconOnly,
            width: cur.width
        )
        profiles.insert(dup, at: activeProfileIndex + 1)
        activeProfileIndex += 1
        selectedID = currentButtons.first?.id
        syncLiveBar(forceRePresent: true)
        statusMessage = L10n.t("Duplicated profile: “\(dup.name)”", "Perfil duplicado: «\(dup.name)»")
    }

    func moveActiveProfile(direction: Int) {
        let target = activeProfileIndex + direction
        guard profiles.indices.contains(activeProfileIndex), profiles.indices.contains(target) else { return }
        profiles.swapAt(activeProfileIndex, target)
        activeProfileIndex = target
        syncLiveBar(forceRePresent: true)
    }

    func pickProfileAppIcon() {
        guard profiles.indices.contains(activeProfileIndex) else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true; panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        if panel.runModal() == .OK, let url = panel.url {
            profiles[activeProfileIndex].customIconData = IconHelper.pngData(from: NSWorkspace.shared.icon(forFile: url.path), pixels: 64)
            syncLiveBar()
        }
    }

    func pickProfileImageIcon() {
        guard profiles.indices.contains(activeProfileIndex) else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true; panel.canChooseDirectories = false
        panel.allowedContentTypes = [.png, .jpeg, .icns, .tiff, .image]
        if panel.runModal() == .OK, let url = panel.url, let img = NSImage(contentsOf: url) {
            profiles[activeProfileIndex].customIconData = IconHelper.pngData(from: img, pixels: 64)
            syncLiveBar()
        }
    }

    func openAccessibilitySettings() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func confirmDeleteActiveProfile() {
        guard profiles.count > 1, let p = activeProfile else { return }
        let alert = NSAlert()
        alert.messageText = L10n.t("Delete profile “\(p.name)”?", "¿Eliminar el perfil «\(p.name)»?")
        alert.informativeText = L10n.t("All buttons configured in this profile will be removed.", "Se eliminarán los botones configurados en este perfil.")
        alert.addButton(withTitle: L10n.t("Delete", "Eliminar"))
        alert.addButton(withTitle: L10n.t("Cancel", "Cancelar"))
        alert.alertStyle = .warning
        if alert.runModal() == .alertFirstButtonReturn {
            deleteActiveProfile()
        }
    }

    func deleteActiveProfile() {
        guard profiles.count > 1, profiles.indices.contains(activeProfileIndex) else { return }
        profiles.remove(at: activeProfileIndex)
        activeProfileIndex = max(0, activeProfileIndex - 1)
        selectedID = currentButtons.first?.id
        syncLiveBar(forceRePresent: true)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLogin = enabled
        let agentsDir = launchAgentURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: agentsDir, withIntermediateDirectories: true)
        if enabled {
            let execPath = Bundle.main.executablePath ?? "/Applications/TouchBar Studio.app/Contents/MacOS/TouchBarStudio"
            let plist: [String: Any] = [
                "Label": "com.cristian.touchbar-studio",
                "ProgramArguments": [execPath, "--background"],
                "RunAtLoad": true,
                "KeepAlive": false
            ]
            if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
                try? data.write(to: launchAgentURL)
            }
            statusMessage = L10n.t("Launch at login enabled (starts in background with macOS)", "Inicio automático activado (arrancará en segundo plano con macOS)")
        } else {
            try? FileManager.default.removeItem(at: launchAgentURL)
            statusMessage = L10n.t("Launch at login disabled", "Inicio automático desactivado")
        }
    }

    func importConfigJSON() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        reviewReplacement { try ConfigurationStore.decode(Data(contentsOf: url)) }
    }

    func restoreBackup() {
        reviewReplacement {
            let source = FileManager.default.fileExists(atPath: files.backup.path) ? files.backup : files.original
            return try ConfigurationStore.decode(Data(contentsOf: source))
        }
    }

    func resetConfiguration() { reviewReplacement { defaultConfiguration() } }

    private func reviewReplacement(_ read: () throws -> StudioConfigV3) {
        do {
            let candidate = try read()
            let review = ImportReview(items: ReviewableAction.list(candidate))
            guard let approved = review.present(importing: true) else { return }
            try install(candidate, approved: approved)
            LiveTouchBarEngine.shared.closeClipboard()
            syncLiveBar(forceRePresent: true)
            statusMessage = L10n.t("Configuration loaded", "Configuración cargada")
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }

    func install(_ candidate: StudioConfigV3, approved: [ReviewableAction]) throws {
        if !files.blocked && !flushPendingChanges() {
            throw NSError(domain: "TouchBarStudio", code: 1, userInfo: [NSLocalizedDescriptionKey: persistenceError ?? ""])
        }
        var config = candidate
        config.authorizationScope = UUID()
        config.schemaVersion = 3
        config.miniApps?.clipboardHistoryEnabled = false
        for i in config.profiles.indices {
            for j in config.profiles[i].buttons.indices where config.profiles[i].buttons[j].kind != .customScript {
                config.profiles[i].buttons[j].script = ""
            }
        }
        config.rightWidgets = config.rightWidgets?.map { widget in
            var copy = widget
            if copy.kind != .pinnedScript { copy.script = "" }
            return copy
        }
        do { try files.save(config, recovering: files.blocked) }
        catch { reportPersistenceError(error); throw error }
        apply(config)
        actions.replaceGrants(approved, scope: scope)
    }

    func requiresReview(_ action: ReviewableAction?) -> Bool {
        guard let action else { return false }
        return !actions.allows(action, scope: scope)
    }

    private func actionsChanged() {
        guard !applying else { return }
        let retained = ReviewableAction.list(snapshot()).filter { actions.allows($0, scope: scope) }
        actions.replaceGrants(retained, scope: scope)
        scheduleSave()
    }

    func reviewActions() {
        let review = ImportReview(items: ReviewableAction.list(snapshot()))
        review.selection = Set(review.items.filter { actions.allows($0, scope: scope) }.map(\.id))
        guard let approved = review.present(importing: false) else { return }
        actions.replaceGrants(approved, scope: scope)
        statusMessage = L10n.t("Permissions updated", "Permisos actualizados")
    }

    func runReviewedAction(_ action: ReviewableAction) {
        switch actions.run(action, scope: scope) {
        case .blocked:
            statusMessage = L10n.t("Blocked. Review actions in System.", "Acción bloqueada. Revisa las acciones en Sistema.")
            NSApp.activate(ignoringOtherApps: true)
            reviewActions()
        case .started: statusMessage = L10n.t("Action started", "Acción iniciada")
        case .failed: statusMessage = L10n.t("Could not start action", "No se pudo iniciar la acción")
        }
    }

    func exportConfigJSON() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "TouchBarStudio-Backup.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try files.export(snapshot(), to: url)
            statusMessage = L10n.t("Configuration exported", "Configuración exportada")
        } catch { statusMessage = error.localizedDescription }
    }

    private func snapshot() -> StudioConfigV3 {
        StudioConfigV3(
            authorizationScope: scope,
            profiles: profiles,
            activeProfileIndex: activeProfileIndex,
            barTheme: barTheme,
            keepControlStripOnRight: keepControlStripOnRight,
            showProfileSwitcher: showProfileSwitcher,
            showLiveMic: rightWidgets.contains(where: { $0.kind == .mic && $0.enabled }),
            showLivePomodoro: rightWidgets.contains(where: { $0.kind == .pomodoro && $0.enabled }),
            showLiveCPU: rightWidgets.contains(where: { $0.kind == .cpu && $0.enabled }),
            showLiveMedia: rightWidgets.contains(where: { $0.kind == .media && $0.enabled }),
            showSliders: rightWidgets.contains(where: { ($0.kind == .volume || $0.kind == .brightness) && $0.enabled }),
            showLiveBattery: rightWidgets.contains(where: { $0.kind == .battery && $0.enabled }),
            showLiveClock: rightWidgets.contains(where: { $0.kind == .clock && $0.enabled }),
            liveBarEnabled: liveBarEnabled,
            appAppearance: appAppearance,
            rightWidgets: rightWidgets,
            idleConfig: idleConfig,
            touchBarBrightness: touchBarBrightness,
            miniApps: miniApps,
            clockFormat: clockFormat,
            appLanguage: appLanguage
        )
    }

    @discardableResult
    func saveConfigImmediate() -> Bool {
        guard !applying, !files.blocked else { return false }
        saveWorkItem?.cancel()
        saveWorkItem = nil
        do {
            try files.save(snapshot())
            dirty = false
            persistenceError = nil
            return true
        } catch {
            dirty = true
            reportPersistenceError(error)
            return false
        }
    }

    @discardableResult
    func flushPendingChanges() -> Bool {
        !dirty || saveConfigImmediate()
    }

    func scheduleSave() {
        guard !applying, !files.blocked else { return }
        dirty = true
        saveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { _ = self?.flushPendingChanges() }
        }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: item)
    }

    func syncLiveBar(forceRePresent: Bool = false) {
        LiveTouchBarEngine.shared.sync(from: self, forceRePresent: forceRePresent)
        statusMessage = liveBarEnabled
            ? L10n.t("Touch Bar live · Profile “\(activeProfile?.name ?? "")” (\(barTheme.localizedName))", "Touch Bar activa · Perfil «\(activeProfile?.name ?? "")» (\(barTheme.localizedName))")
            : L10n.t("Custom Touch Bar paused (using macOS default)", "Barra personalizada en pausa (usando Touch Bar de macOS)")
    }

    func executeButton(_ id: UUID) {
        guard let item = currentButtons.first(where: { $0.id == id }) else { return }
        if let action = ReviewableAction(item, profile: activeProfile?.name ?? "") {
            runReviewedAction(action)
            return
        }
        statusMessage = L10n.t("Executed: “\(item.title)”", "Ejecutado: «\(item.title)»")

        // Built-in zero-permission screen lock
        if item.kind == .customScript && item.script == "#builtin:lock" {
            SystemTouchBarBridge.lockScreenNow()
            return
        }

        // Built-in 1-tap universal Spanish+English autocorrect (works in Electron/Antigravity/Chrome)
        if item.kind == .customScript && item.script == "#builtin:autocorrect" {
            if !AXIsProcessTrusted() {
                statusMessage = L10n.t("Accessibility permission required — enable it in System", "Falta permiso de Accesibilidad — actívalo en la pestaña Sistema")
                openAccessibilitySettings()
                return
            }
            AutocorrectHelper.runOnFocusedField { [weak self] msg in
                self?.statusMessage = msg
            }
            return
        }

        // Built-in local IP copy with native TouchBar Studio notification
        if item.kind == .customScript && item.script == "#builtin:copyip" {
            copyLocalIPWithNotification()
            return
        }

        // Check Accessibility before running window snap or hotkeys
        if item.kind == .windowAction || item.kind == .hotkey {
            accessibilityGranted = AXIsProcessTrusted()
            if !accessibilityGranted {
                statusMessage = L10n.t("Accessibility permission required — enable it in System", "Falta permiso de Accesibilidad — actívalo en la pestaña Sistema")
                openAccessibilitySettings()
                return
            }
        }

        switch item.kind {
        case .windowAction:
            let snap = WindowSnapAction(rawValue: item.targetValue) ?? .leftHalf
            statusMessage = WindowSnapHelper.snapFrontmostWindow(snap)
            return
        case .hotkey:
            if WindowSnapHelper.postHotkey(key: item.hotkeyKey, cmd: item.hotkeyCmd, shift: item.hotkeyShift, opt: item.hotkeyOpt, ctrl: item.hotkeyCtrl) {
                return
            }
        case .app:
            let appName = item.targetValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !appName.isEmpty {
                let candidates = appName.hasPrefix("/") ? [appName] : [
                    "/Applications/\(appName).app", "/System/Applications/\(appName).app",
                    "/System/Applications/Utilities/\(appName).app",
                    FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/\(appName).app").path
                ]
                if let path = candidates.first(where: { FileManager.default.fileExists(atPath: $0) }) {
                    let cfg = NSWorkspace.OpenConfiguration(); cfg.activates = true
                    NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: cfg, completionHandler: nil)
                    return
                }
            }
        case .fileOrFolder:
            let path = item.targetValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !path.isEmpty { NSWorkspace.shared.open(URL(fileURLWithPath: path)); return }
        case .webURL:
            var u = item.targetValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !u.isEmpty {
                if !u.contains("://") { u = "https://" + u }
                if let url = URL(string: u), ["http", "https"].contains(url.scheme?.lowercased() ?? "") { NSWorkspace.shared.open(url); return }
            }
        default: break
        }
        statusMessage = L10n.t("Action unavailable", "Acción no disponible")
    }

    func addAppButton(appName: String, compact: Bool = true) {
        var b = StudioButtonItem(
            title: appName, color: RGBAColor(r: 0.96, g: 0.96, b: 0.98), sfSymbol: "app.badge",
            customIconBase64: IconHelper.appIconPNG(appNameOrPath: appName)?.base64EncodedString(),
            iconOnly: compact, width: compact ? 44 : 100, kind: .app, targetValue: appName
        )
        b.rebuildScriptFromShortcut()
        currentButtons.append(b)
        selectedID = b.id
        syncLiveBar()
    }

    func addAutocorrectButton() {
        let b = StudioButtonItem(
            title: L10n.t("Spell", "Corregir"),
            color: RGBAColor(r: 0.69, g: 0.66, b: 1.0),
            sfSymbol: "textformat.abc.dottedunderline",
            iconOnly: false,
            width: 84,
            kind: .customScript,
            script: "#builtin:autocorrect"
        )
        currentButtons.append(b)
        selectedID = b.id
        syncLiveBar()
    }

    func addShortcut(kind: ShortcutKind) {
        var item: StudioButtonItem
        switch kind {
        case .app:
            addAppButton(appName: installedApps.contains("Safari") ? "Safari" : (installedApps.first ?? "Finder"), compact: true)
            return
        case .fileOrFolder:
            let dl = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path
            item = StudioButtonItem(title: L10n.t("Downloads", "Descargas"), color: RGBAColor(r: 0.49, g: 0.91, b: 0.67), sfSymbol: "folder.fill", iconOnly: false, width: 96, kind: .fileOrFolder, targetValue: dl)
            item.rebuildScriptFromShortcut()
        case .webURL:
            item = StudioButtonItem(title: "YouTube", color: RGBAColor(r: 1.0, g: 0.54, b: 0.50), sfSymbol: "globe", iconOnly: false, width: 92, kind: .webURL, targetValue: "https://youtube.com")
            item.rebuildScriptFromShortcut()
        case .hotkey:
            item = StudioButtonItem(title: "⌘C", color: RGBAColor(r: 1.0, g: 0.81, b: 0.44), sfSymbol: "keyboard", iconOnly: false, width: 62, kind: .hotkey, hotkeyKey: "c", hotkeyCmd: true)
            item.rebuildScriptFromShortcut()
        case .windowAction:
            item = StudioButtonItem(title: L10n.t("Left Half", "Mitad Izq"), color: RGBAColor(r: 0.39, g: 0.76, b: 1.0), sfSymbol: WindowSnapAction.leftHalf.sfSymbol, iconOnly: false, width: 88, kind: .windowAction, targetValue: WindowSnapAction.leftHalf.rawValue)
            item.rebuildScriptFromShortcut()
        case .macShortcut:
            let sc = macShortcuts.first ?? "WhatsApp"
            item = StudioButtonItem(title: sc, color: RGBAColor(r: 0.69, g: 0.66, b: 1.0), sfSymbol: "bolt.fill", iconOnly: false, width: 96, kind: .macShortcut, targetValue: sc)
            item.rebuildScriptFromShortcut()
        case .customScript:
            let doneWord = L10n.t("Done", "Listo")
            item = StudioButtonItem(title: L10n.t("Action", "Acción"), color: RGBAColor(r: 0.39, g: 0.76, b: 1.0), sfSymbol: "terminal.fill", iconOnly: false, width: 88, kind: .customScript, script: "#!/bin/zsh\nosascript -e 'display notification \"\(doneWord)\" with title \"TouchBar Studio\"'\n")
        }
        currentButtons.append(item)
        selectedID = item.id
        syncLiveBar()
    }

    func pickFileOrApp(for id: UUID, appsOnly: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true; panel.canChooseDirectories = !appsOnly
        if appsOnly { panel.directoryURL = URL(fileURLWithPath: "/Applications"); panel.allowedContentTypes = [.application] }
        if panel.runModal() == .OK, let url = panel.url,
           let idx = currentButtons.firstIndex(where: { $0.id == id }) {
            if appsOnly {
                let name = url.deletingPathExtension().lastPathComponent
                currentButtons[idx].kind = .app; currentButtons[idx].targetValue = name; currentButtons[idx].title = name
            } else {
                currentButtons[idx].kind = .fileOrFolder; currentButtons[idx].targetValue = url.path; currentButtons[idx].title = url.lastPathComponent
            }
            currentButtons[idx].customIconData = IconHelper.pngData(from: NSWorkspace.shared.icon(forFile: url.path), pixels: 64)
            currentButtons[idx].rebuildScriptFromShortcut()
            syncLiveBar()
        }
    }

    func pickAppIconOnly(for id: UUID) {
        let panel = NSOpenPanel(); panel.canChooseFiles = true; panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications"); panel.allowedContentTypes = [.application]
        if panel.runModal() == .OK, let url = panel.url, let idx = currentButtons.firstIndex(where: { $0.id == id }) {
            currentButtons[idx].customIconData = IconHelper.pngData(from: NSWorkspace.shared.icon(forFile: url.path), pixels: 64)
            syncLiveBar()
        }
    }

    func pickCustomImageIcon(for id: UUID) {
        let panel = NSOpenPanel(); panel.canChooseFiles = true; panel.canChooseDirectories = false
        panel.allowedContentTypes = [.png, .jpeg, .icns, .tiff, .image]
        if panel.runModal() == .OK, let url = panel.url, let img = NSImage(contentsOf: url),
           let idx = currentButtons.firstIndex(where: { $0.id == id }) {
            currentButtons[idx].customIconData = IconHelper.pngData(from: img, pixels: 64)
            syncLiveBar()
        }
    }

    func moveButtons(from source: IndexSet, to destination: Int) {
        currentButtons.move(fromOffsets: source, toOffset: destination)
        syncLiveBar()
    }

    func moveButton(id: UUID, direction: Int) {
        guard let idx = currentButtons.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + direction
        guard target >= 0 && target < currentButtons.count else { return }
        currentButtons.swapAt(idx, target)
        syncLiveBar()
    }

    func deleteButton(id: UUID) {
        currentButtons.removeAll { $0.id == id }
        selectedID = currentButtons.first?.id
        syncLiveBar()
    }

    func applyPalette(_ colors: [RGBAColor], surface: TouchBarSurfaceTheme? = nil) {
        if let s = surface { barTheme = s }
        for i in currentButtons.indices { currentButtons[i].color = colors[i % colors.count] }
        syncLiveBar()
    }

    // MARK: - Right-Side Management

    func addRightWidget(kind: RightWidgetKind) {
        var item = RightWidgetItem.makeDefault(kind, enabled: true)
        if kind == .pinnedApp {
            let app = installedApps.contains("Safari") ? "Safari" : (installedApps.first ?? "Finder")
            item.targetValue = app
            item.customTitle = app
            item.customIconData = IconHelper.appIconPNG(appNameOrPath: app)
        } else if kind == .pinnedScript {
            let doneWord = L10n.t("Done", "Listo")
            item.customTitle = L10n.t("Action", "Acción")
            item.script = "#!/bin/zsh\nosascript -e 'display notification \"\(doneWord)\" with title \"TouchBar Studio\"'\n"
        }
        // Insert before .close if present so Close stays at the far right by default
        if kind != .close, let closeIdx = rightWidgets.firstIndex(where: { $0.kind == .close }) {
            rightWidgets.insert(item, at: closeIdx)
        } else {
            rightWidgets.append(item)
        }
        selectedRightID = item.id
        syncLiveBar()
    }

    func moveRightWidgets(from source: IndexSet, to destination: Int) {
        rightWidgets.move(fromOffsets: source, toOffset: destination)
        syncLiveBar()
    }

    func moveRightWidget(id: UUID, direction: Int) {
        guard let idx = rightWidgets.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + direction
        guard target >= 0 && target < rightWidgets.count else { return }
        rightWidgets.swapAt(idx, target)
        syncLiveBar()
    }

    func deleteRightWidget(id: UUID) {
        rightWidgets.removeAll { $0.id == id }
        selectedRightID = rightWidgets.first?.id
        syncLiveBar()
    }

    func resetRightWidgetsDefault() {
        rightWidgets = makeMigratedRightWidgets(media: false, cpu: false, pomo: false, mic: true, sliders: true, battery: true, clock: true)
        selectedRightID = rightWidgets.first?.id
        syncLiveBar(forceRePresent: true)
        statusMessage = L10n.t("Right dock restored to defaults", "Barra derecha restaurada a valores por defecto")
    }

    func pickAppForRightWidget(id: UUID) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true; panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        if panel.runModal() == .OK, let url = panel.url,
           let idx = rightWidgets.firstIndex(where: { $0.id == id }) {
            let name = url.deletingPathExtension().lastPathComponent
            rightWidgets[idx].targetValue = name
            rightWidgets[idx].customTitle = name
            rightWidgets[idx].customIconData = IconHelper.pngData(from: NSWorkspace.shared.icon(forFile: url.path), pixels: 64)
            syncLiveBar()
        }
    }

    func pickImageIconForRightWidget(id: UUID) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true; panel.canChooseDirectories = false
        panel.allowedContentTypes = [.png, .jpeg, .icns, .tiff, .image]
        if panel.runModal() == .OK, let url = panel.url, let img = NSImage(contentsOf: url),
           let idx = rightWidgets.firstIndex(where: { $0.id == id }) {
            rightWidgets[idx].customIconData = IconHelper.pngData(from: img, pixels: 64)
            syncLiveBar()
        }
    }

    func toggleIdlePreview() {
        isPreviewingIdle.toggle()
        if isPreviewingIdle {
            liveBarEnabled = true
            LiveTouchBarEngine.shared.enterIdleMode(preview: true)
        } else {
            LiveTouchBarEngine.shared.exitIdleMode()
        }
    }

    // MARK: - Mini-Apps Engine (Pomodoro Pro, Caffeine, Stopwatch, Clipboard, Mini To-Do, Weather)

    func isRightWidgetEnabled(_ kind: RightWidgetKind) -> Bool {
        rightWidgets.contains(where: { $0.kind == kind && $0.enabled })
    }

    func setRightWidgetEnabled(_ kind: RightWidgetKind, _ enabled: Bool) {
        if let idx = rightWidgets.firstIndex(where: { $0.kind == kind }) {
            rightWidgets[idx].enabled = enabled
        } else if enabled {
            addRightWidget(kind: kind)
            return
        }
        syncLiveBar()
    }

    func playSystemSound(_ name: String) {
        guard name != "Sin sonido", !name.isEmpty else { return }
        if let s = NSSound(named: NSSound.Name(name)) {
            s.play()
        } else {
            NSSound.beep()
        }
    }

    private func todayKey() -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f.string(from: Date())
    }

    private func resetDailyPomoCountIfNeeded() {
        let today = todayKey()
        if miniApps.pomoLastDate != today {
            miniApps.pomoLastDate = today
            miniApps.pomoCompletedToday = 0
        }
    }

    func formattedPomo() -> String {
        let m = max(0, pomoSecondsLeft) / 60
        let s = max(0, pomoSecondsLeft) % 60
        return String(format: "%02d:%02d", m, s)
    }

    func pomoToggleStartPause() {
        if pomoFlashTicksLeft > 0 {
            pomoFlashTicksLeft = 0
            pomoAlertFlash = false
        }
        if pomoRunning {
            pomoRunning = false
            statusMessage = L10n.t("Pomodoro paused (\(formattedPomo()))", "Pomodoro en pausa (\(formattedPomo()))")
        } else {
            if pomoSecondsLeft <= 0 {
                pomoSecondsLeft = (pomoIsBreak ? miniApps.pomoBreakMinutes : miniApps.pomoWorkMinutes) * 60
            }
            pomoRunning = true
            statusMessage = pomoIsBreak
                ? L10n.t("Break started (\(formattedPomo()))", "Descanso iniciado (\(formattedPomo()))")
                : L10n.t("Pomodoro focusing (\(formattedPomo()))", "Pomodoro en foco (\(formattedPomo()))")
        }
        LiveTouchBarEngine.shared.refreshWidgetsUI(store: self)
    }

    func pomoReset() {
        pomoRunning = false
        pomoFlashTicksLeft = 0
        pomoAlertFlash = false
        pomoSecondsLeft = max(1, pomoIsBreak ? miniApps.pomoBreakMinutes : miniApps.pomoWorkMinutes) * 60
        statusMessage = L10n.t("Pomodoro reset (\(formattedPomo()))", "Pomodoro reiniciado (\(formattedPomo()))")
        LiveTouchBarEngine.shared.refreshWidgetsUI(store: self)
    }

    func pomoSwitchPhase() {
        pomoRunning = false
        pomoFlashTicksLeft = 0
        pomoAlertFlash = false
        pomoIsBreak.toggle()
        pomoSecondsLeft = max(1, pomoIsBreak ? miniApps.pomoBreakMinutes : miniApps.pomoWorkMinutes) * 60
        statusMessage = pomoIsBreak
            ? L10n.t("Break Mode (\(miniApps.pomoBreakMinutes) min)", "Modo Descanso (\(miniApps.pomoBreakMinutes) min)")
            : L10n.t("Focus Mode (\(miniApps.pomoWorkMinutes) min)", "Modo Trabajo (\(miniApps.pomoWorkMinutes) min)")
        LiveTouchBarEngine.shared.refreshWidgetsUI(store: self)
    }

    func toggleCaffeine() {
        if caffeineActive {
            stopCaffeine()
            statusMessage = L10n.t("Caffeine disabled (normal macOS sleep)", "Cafeína desactivada (reposo normal de macOS)")
        } else {
            startCaffeine()
        }
        LiveTouchBarEngine.shared.refreshWidgetsUI(store: self)
    }

    private func startCaffeine() {
        stopCaffeine()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        if miniApps.caffeineDurationMinutes > 0 {
            let secs = miniApps.caffeineDurationMinutes * 60
            p.arguments = ["-di", "-t", "\(secs)"]
            caffeineEndsAt = Date().addingTimeInterval(TimeInterval(secs))
            statusMessage = L10n.t("Keeping Mac awake for \(miniApps.caffeineDurationMinutes) min ☕", "Mac despierto por \(miniApps.caffeineDurationMinutes) min ☕")
        } else {
            p.arguments = ["-di"]
            caffeineEndsAt = nil
            statusMessage = L10n.t("Keeping Mac awake indefinitely ☕", "Mac despierto indefinidamente ☕")
        }
        do {
            try p.run()
            caffeineProcess = p
            caffeineActive = true
        } catch {
            caffeineActive = false
            statusMessage = L10n.t("Could not start caffeinate", "No se pudo iniciar caffeinate")
        }
    }

    func stopCaffeine() {
        if let p = caffeineProcess, p.isRunning {
            p.terminate()
        }
        caffeineProcess = nil
        caffeineActive = false
        caffeineEndsAt = nil
    }

    func formattedCaffeineRemaining() -> String {
        guard caffeineActive else { return L10n.t("Inactive", "Inactivo") }
        guard let end = caffeineEndsAt else { return L10n.t("Active (no limit)", "Activo (sin límite)") }
        let rem = max(0, Int(end.timeIntervalSinceNow))
        let m = rem / 60
        let s = rem % 60
        let activeWord = L10n.t("Active", "Activo")
        return String(format: "\(activeWord) (%02d:%02d)", m, s)
    }

    func formattedStopwatch() -> String {
        let h = stopwatchSeconds / 3600
        let m = (stopwatchSeconds % 3600) / 60
        let s = stopwatchSeconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    func stopwatchToggle() {
        stopwatchRunning.toggle()
        statusMessage = stopwatchRunning
            ? L10n.t("Stopwatch running", "Cronómetro en marcha")
            : L10n.t("Stopwatch paused (\(formattedStopwatch()))", "Cronómetro en pausa (\(formattedStopwatch()))")
        LiveTouchBarEngine.shared.refreshWidgetsUI(store: self)
    }

    func stopwatchLap() {
        stopwatchLaps.insert("#\(stopwatchLaps.count + 1)  ·  \(formattedStopwatch())", at: 0)
        if stopwatchLaps.count > 8 { stopwatchLaps.removeLast() }
    }

    func stopwatchReset() {
        stopwatchRunning = false
        stopwatchSeconds = 0
        stopwatchLaps.removeAll()
        LiveTouchBarEngine.shared.refreshWidgetsUI(store: self)
    }

    private func configureClipboard() {
        let enabled = preferences.bool(forKey: ClipboardHistory.consentKey)
        clipboard.configure(enabled, change: enabled ? NSPasteboard.general.changeCount : 0)
    }

    func setClipboardConsent(_ enabled: Bool) {
        showClipboardChoice = false
        preferences.removeObject(forKey: "clipboard.pendingChoice")
        preferences.set(enabled, forKey: ClipboardHistory.consentKey)
        pendingPaste?.cancel()
        configureClipboard()
        LiveTouchBarEngine.shared.closeClipboard()
    }

    func pollClipboardIfNeeded() {
        guard clipboard.enabled else { return }
        let pb = NSPasteboard.general
        let count = pb.changeCount
        guard clipboard.hasChange(count) else { return }
        let skip = AutocorrectHelper.isBusy || AutocorrectHelper.lastInternalChange == count
        clipboard.poll(change: count, skip: skip, types: {
            pb.types?.map(\.rawValue) ?? []
        }, read: {
            let string = pb.string(forType: .string)
            return pb.changeCount == count ? string : nil
        })
    }

    func copyClipboardEntry(_ id: UUID, andPaste: Bool) {
        guard clipboard.enabled, let entry = clipboardHistory.first(where: { $0.id == id }) else { return }
        pendingPaste?.cancel()
        let pb = NSPasteboard.general
        pb.clearContents()
        guard pb.setString(entry.text, forType: .string) else { return }
        let count = pb.changeCount
        pollClipboardIfNeeded()
        statusMessage = L10n.t("Copied to clipboard", "Copiado al portapapeles")
        if andPaste && AXIsProcessTrusted() {
            pendingPaste = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 60_000_000)
                guard !Task.isCancelled, let self, self.clipboard.enabled, pb.changeCount == count else { return }
                if WindowSnapHelper.postHotkey(key: "v", cmd: true, shift: false, opt: false, ctrl: false) {
                    self.statusMessage = L10n.t("Pasted from history", "Pegado desde el historial")
                }
            }
        }
    }

    func clearClipboardHistory() {
        pendingPaste?.cancel()
        clipboard.clear(change: NSPasteboard.general.changeCount)
        LiveTouchBarEngine.shared.closeClipboard()
        statusMessage = L10n.t("Clipboard history cleared", "Historial del portapapeles limpiado")
    }

    func addTodo() {
        let t = newTodoText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        miniApps.todos.insert(TodoItem(title: t), at: 0)
        newTodoText = ""
        scheduleSave()
        LiveTouchBarEngine.shared.refreshWidgetsUI(store: self)
    }

    func toggleTodo(id: UUID) {
        guard let idx = miniApps.todos.firstIndex(where: { $0.id == id }) else { return }
        miniApps.todos[idx].done.toggle()
        scheduleSave()
        LiveTouchBarEngine.shared.refreshWidgetsUI(store: self)
    }

    func deleteTodo(id: UUID) {
        miniApps.todos.removeAll { $0.id == id }
        scheduleSave()
        LiveTouchBarEngine.shared.refreshWidgetsUI(store: self)
    }

    func clearCompletedTodos() {
        miniApps.todos.removeAll { $0.done }
        scheduleSave()
        LiveTouchBarEngine.shared.refreshWidgetsUI(store: self)
    }

    func topActiveTodoTitle() -> String {
        let pending = miniApps.todos.filter { !$0.done }
        guard let first = pending.first else { return L10n.t("No tasks", "Sin tareas") }
        let t = first.title
        return t.count > 13 ? String(t.prefix(12)) + "…" : t
    }

    func refreshWeather(notifyStatus: Bool = false) {
        let city = miniApps.weatherCity.trimmingCharacters(in: .whitespacesAndNewlines)
        let useF = miniApps.weatherUseFahrenheit
        let encoded = city.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
        let unitFlag = useF ? "&u" : "&m"
        let urlStr = "https://wttr.in/\(encoded)?format=%l%7C%t%7C%C\(unitFlag)"
        guard let url = URL(string: urlStr) else { return }

        Task {
            var req = URLRequest(url: url)
            req.timeoutInterval = 8
            req.setValue("curl/8.0", forHTTPHeaderField: "User-Agent")
            if let (data, _) = try? await URLSession.shared.data(for: req),
               let raw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               raw.contains("|") {
                let parts = raw.components(separatedBy: "|")
                if parts.count >= 3 {
                    let loc = parts[0].components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces) ?? parts[0]
                    let temp = parts[1].replacingOccurrences(of: "+", with: "").replacingOccurrences(of: "C", with: "").replacingOccurrences(of: "F", with: "").trimmingCharacters(in: .whitespaces)
                    let cond = parts[2].trimmingCharacters(in: .whitespaces)
                    let lower = cond.lowercased()
                    let sym: String
                    if lower.contains("thunder") || lower.contains("storm") { sym = "cloud.bolt.rain.fill" }
                    else if lower.contains("rain") || lower.contains("drizzle") || lower.contains("shower") { sym = "cloud.rain.fill" }
                    else if lower.contains("snow") || lower.contains("sleet") { sym = "snowflake" }
                    else if lower.contains("fog") || lower.contains("mist") || lower.contains("haze") { sym = "cloud.fog.fill" }
                    else if lower.contains("partly") || lower.contains("patchy") { sym = "cloud.sun.fill" }
                    else if lower.contains("cloud") || lower.contains("overcast") { sym = "cloud.fill" }
                    else { sym = "sun.max.fill" }

                    self.weatherLocation = loc
                    self.weatherTemp = temp.isEmpty ? "--°" : temp
                    self.weatherCondition = cond
                    self.weatherSymbol = sym
                    if notifyStatus {
                        self.statusMessage = L10n.t("Weather in \(loc): \(self.weatherTemp) · \(cond)", "Clima en \(loc): \(self.weatherTemp) · \(cond)")
                    }
                    LiveTouchBarEngine.shared.refreshWidgetsUI(store: self)
                }
            }
        }
    }

    func tickOneSecond() -> Bool {
        var needsBarRefresh = false

        // 1. Pomodoro Pro countdown & flash alert
        if pomoFlashTicksLeft > 0 {
            pomoFlashTicksLeft -= 1
            pomoAlertFlash = (pomoFlashTicksLeft % 2 == 1)
            if pomoFlashTicksLeft == 0 { pomoAlertFlash = false }
            needsBarRefresh = true
        }
        if pomoRunning {
            if pomoSecondsLeft > 0 {
                pomoSecondsLeft -= 1
                needsBarRefresh = true
            } else {
                pomoRunning = false
                pomoFlashTicksLeft = 8
                pomoAlertFlash = true
                playSystemSound(miniApps.pomoSoundName)

                let finishedWork = !pomoIsBreak
                if finishedWork {
                    resetDailyPomoCountIfNeeded()
                    miniApps.pomoCompletedToday += 1
                    scheduleSave()
                }
                let notifTitle = finishedWork ? L10n.t("Pomodoro Complete", "Pomodoro completado") : L10n.t("Break Finished", "Descanso terminado")
                let notifBody = finishedWork
                    ? L10n.t("Great focus! Take a \(miniApps.pomoBreakMinutes) min break.", "¡Excelente foco! Tómate \(miniApps.pomoBreakMinutes) min de descanso.")
                    : L10n.t("Ready for another \(miniApps.pomoWorkMinutes) min session!", "¡Listo para otra sesión de \(miniApps.pomoWorkMinutes) min!")
                NotificationHelper.shared.post(
                    title: notifTitle,
                    body: notifBody,
                    identifier: "com.cristian.touchbar-studio.pomodoro"
                )
                if miniApps.pomoAutoBreak {
                    pomoIsBreak.toggle()
                }
                pomoSecondsLeft = max(1, pomoIsBreak ? miniApps.pomoBreakMinutes : miniApps.pomoWorkMinutes) * 60
                statusMessage = notifTitle
                needsBarRefresh = true
            }
        }

        // 2. Stopwatch tick
        if stopwatchRunning {
            stopwatchSeconds += 1
            needsBarRefresh = true
        }

        // 3. Caffeine timer expiration check
        if caffeineActive {
            if let end = caffeineEndsAt, Date() >= end {
                stopCaffeine()
                statusMessage = L10n.t("Caffeine timer finished", "Temporizador de Cafeína finalizado")
                NotificationHelper.shared.post(
                    title: L10n.t("Caffeine Finished", "Cafeína finalizada"),
                    body: L10n.t("Normal macOS sleep restored.", "Reposo normal de macOS restaurado."),
                    identifier: "com.cristian.touchbar-studio.caffeine"
                )
                needsBarRefresh = true
            } else if let p = caffeineProcess, !p.isRunning {
                stopCaffeine()
                needsBarRefresh = true
            }
        }

        // 4. Lightweight clipboard history monitor
        pollClipboardIfNeeded()

        // 5. Auto-refresh weather every 20 minutes (1200 ticks)
        weatherTickCounter += 1
        if weatherTickCounter >= 1200 {
            weatherTickCounter = 0
            refreshWeather()
        }

        return needsBarRefresh
    }

    // MARK: - Lightweight Native GitHub Update Checker

    func checkForUpdates(userInitiated: Bool) {
        if isCheckingUpdates { return }
        if !userInitiated && !UpdateChecker.shouldRunAutomaticCheck(preferences: preferences) {
            return
        }
        isCheckingUpdates = true
        if userInitiated {
            lastUpdateStatusText = L10n.t("Checking GitHub Releases…", "Consultando GitHub Releases…")
        }
        let current = UpdateChecker.currentAppVersion()
        Task { @MainActor [weak self] in
            let result = await UpdateChecker.fetchLatestRelease(currentVersion: current)
            guard let self else { return }
            self.isCheckingUpdates = false
            switch result {
            case .updateAvailable(let info):
                UpdateChecker.recordCheckTimestamp(preferences: self.preferences)
                self.availableUpdate = info
                let msg = L10n.t("Update available: v\(info.version)", "Nueva versión disponible: v\(info.version)")
                self.lastUpdateStatusText = msg
                self.statusMessage = msg
            case .upToDate(let currentVer):
                UpdateChecker.recordCheckTimestamp(preferences: self.preferences)
                self.availableUpdate = nil
                let msg = L10n.t("Up to date (v\(currentVer))", "Actualizado (v\(currentVer))")
                self.lastUpdateStatusText = msg
                if userInitiated { self.statusMessage = msg }
            case .failed:
                if userInitiated {
                    let msg = L10n.t("Could not reach GitHub Releases", "No se pudo consultar GitHub Releases")
                    self.lastUpdateStatusText = msg
                    self.statusMessage = msg
                }
            }
        }
    }

    func openAvailableUpdate() {
        let target = availableUpdate?.releaseURL ?? UpdateChecker.releasesPageURL
        NSWorkspace.shared.open(target)
    }

    private func copyLocalIPWithNotification() {
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/zsh")
            p.arguments = ["-c", "ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null"]
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = Pipe()
            try? p.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            let ip = (String(data: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                let finalIP = ip.isEmpty ? L10n.t("No IP", "Sin IP") : ip
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(finalIP, forType: .string)
                let body = L10n.t("Copied: \(finalIP)", "Copiada: \(finalIP)")
                self.statusMessage = "\(L10n.t("Local IP", "IP Local")) — \(body)"
                NotificationHelper.shared.post(
                    title: L10n.t("Local IP", "IP Local"),
                    body: body,
                    identifier: "com.cristian.touchbar-studio.ip"
                )
            }
        }
    }
}

