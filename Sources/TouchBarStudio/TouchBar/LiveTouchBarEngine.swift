// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import AppKit
import ApplicationServices

// MARK: - Live Touch Bar Engine 4.0

@MainActor
final class LiveTouchBarEngine: NSObject, NSTouchBarDelegate {
    static let shared = LiveTouchBarEngine()
    private let trayIdentifier = NSTouchBarItem.Identifier("com.cristian.touchbar-studio.tray")
    private let profileBtnID = NSTouchBarItem.Identifier("com.cristian.touchbar-studio.profile")
    private let flexSpaceID = NSTouchBarItem.Identifier.flexibleSpace
    private let sliderBackID = NSTouchBarItem.Identifier("com.cristian.touchbar-studio.sliderback")
    private let volSliderID = NSTouchBarItem.Identifier("com.cristian.touchbar-studio.volslider")
    private let brtModeScreenID = NSTouchBarItem.Identifier("com.cristian.touchbar-studio.brtmode.screen")
    private let brtModeBarID = NSTouchBarItem.Identifier("com.cristian.touchbar-studio.brtmode.bar")
    private let brtModeKbID = NSTouchBarItem.Identifier("com.cristian.touchbar-studio.brtmode.kb")
    private let brtSliderID = NSTouchBarItem.Identifier("com.cristian.touchbar-studio.brtslider")
    private let idleCanvasID = NSTouchBarItem.Identifier("com.cristian.touchbar-studio.idlecanvas")

    private enum InlineOverlayMode: String {
        case none
        case volume
        case brightness
        case clipboard
        case todo
        case idle
    }
    private enum BrightnessTarget: String {
        case screen
        case touchBar
        case keyboard
    }
    private var inlineOverlay: InlineOverlayMode = .none
    private var brightnessTarget: BrightnessTarget = .screen

    private var touchBar: NSTouchBar?
    private var currentPlacement: Int64?
    private var trayItem: NSCustomTouchBarItem?
    private var liveButtons: [UUID: ActionTouchButton] = [:]
    private var rightButtons: [UUID: RightActionButton] = [:]
    private var mediaMarqueeViews: [UUID: MarqueeMediaTouchView] = [:]
    private var profileButton: ActionTouchButton?
    private var liveItemsSignature: [String] = []

    private var volSliderItem: NSSliderTouchBarItem?
    private var brtSliderItem: NSSliderTouchBarItem?
    private var overlayBackBtn: NSButton?
    private var brtScreenBtn: NSButton?
    private var brtBarBtn: NSButton?
    private var brtKbBtn: NSButton?
    private var idleCanvasView: IdleAnimationTouchBarView?

    // Live telemetry cache
    private let microphone = MicrophoneController()
    private var pomoRunning: Bool = false
    private var pomoSecondsLeft: Int = 25 * 60
    private var lastCPUString: String = "--%"
    private var lastMediaInfo: (playing: Bool, title: String) = (false, L10n.t("Music", "Música"))
    private var lastBatteryInfo: (percent: Int, charging: Bool, text: String) = (75, false, "—")
    private var lastClockText: String = "00:00"

    // Timers & idle state
    private var fastTimer: Timer?
    private var slowTimer: Timer?
    private var idleTimer: Timer?
    private var lastTouchBarInteraction: Date = Date()
    private var isDisplayAsleep: Bool = false

    weak var store: TouchBarStore?

    func markUserInteraction() {
        lastTouchBarInteraction = Date()
    }

    func setDisplayAsleep(_ asleep: Bool) {
        isDisplayAsleep = asleep
        if asleep {
            idleCanvasView?.stopAnimating()
            mediaMarqueeViews.values.forEach { $0.stopTimer() }
        } else {
            lastTouchBarInteraction = Date()
            mediaMarqueeViews.values.forEach { $0.updateTimerState() }
            if inlineOverlay == .idle && !(store?.isPreviewingIdle ?? false) {
                exitIdleMode()
            }
        }
    }

    func setupTrayToggle(force: Bool = false) {
        if !force, trayItem != nil {
            SystemTouchBarBridge.setControlStripPresence(identifier: trayIdentifier.rawValue, present: true)
            return
        }
        if let old = trayItem {
            SystemTouchBarBridge.removeSystemTrayItem(old)
            trayItem = nil
        }

        let tray = NSCustomTouchBarItem(identifier: trayIdentifier)
        let btn = NSButton(image: NSImage(systemSymbolName: "slider.horizontal.below.rectangle", accessibilityDescription: "TouchBar Studio") ?? NSImage(), target: self, action: #selector(toggleFromTray))
        btn.bezelColor = NSColor(srgbRed: 0.39, green: 0.76, blue: 1.0, alpha: 1.0)
        tray.view = btn
        trayItem = tray
        SystemTouchBarBridge.addSystemTrayItem(tray)
        SystemTouchBarBridge.setControlStripPresence(identifier: trayIdentifier.rawValue, present: true)
    }

    @objc private func toggleFromTray() {
        guard let store else { return }
        markUserInteraction()
        store.liveBarEnabled.toggle()
        store.syncLiveBar(forceRePresent: true)
    }

    private func activeRightWidgets(for store: TouchBarStore) -> [RightWidgetItem] {
        store.rightWidgets.filter { item in
            guard item.enabled else { return false }
            if item.kind == .close && store.keepControlStripOnRight { return false }
            return true
        }
    }

    private func buildIdentifierList(for store: TouchBarStore) -> [NSTouchBarItem.Identifier] {
        if inlineOverlay == .idle {
            return [idleCanvasID]
        }
        if inlineOverlay == .volume {
            return [sliderBackID, volSliderID]
        }
        if inlineOverlay == .brightness {
            return [sliderBackID, brtModeScreenID, brtModeBarID, brtModeKbID, brtSliderID]
        }
        if inlineOverlay == .clipboard {
            var ids = [sliderBackID]
            for entry in store.clipboardHistory.prefix(4) {
                ids.append(NSTouchBarItem.Identifier("com.cristian.tb.clip." + entry.id.uuidString))
            }
            if ids.count == 1 { ids.append(NSTouchBarItem.Identifier("com.cristian.tb.clip.empty")) }
            return ids
        }
        if inlineOverlay == .todo {
            var ids = [sliderBackID]
            let pending = store.miniApps.todos.filter { !$0.done }
            let count = min(4, max(1, pending.count))
            for i in 0..<count {
                ids.append(NSTouchBarItem.Identifier("com.cristian.tb.todo.\(i)"))
            }
            return ids
        }

        var ids: [NSTouchBarItem.Identifier] = []
        if store.showProfileSwitcher && store.profiles.count > 1 {
            ids.append(profileBtnID)
        }
        ids.append(contentsOf: store.currentButtons
            .filter { $0.enabled }
            .map { NSTouchBarItem.Identifier("com.cristian.tb.btn.\($0.id.uuidString)") })

        ids.append(flexSpaceID)

        ids.append(contentsOf: activeRightWidgets(for: store)
            .map { NSTouchBarItem.Identifier("com.cristian.tb.right.\($0.id.uuidString)") })
        return ids
    }

    func enterIdleMode(preview: Bool = false) {
        guard let store, store.liveBarEnabled else { return }
        if inlineOverlay == .idle {
            idleCanvasView?.config = store.idleConfig
            idleCanvasView?.batteryText = lastBatteryInfo.text
            idleCanvasView?.clockFormat = store.clockFormat
            idleCanvasView?.brightnessFactor = store.touchBarBrightness
            return
        }
        inlineOverlay = .idle
        let ids = buildIdentifierList(for: store)
        touchBar?.defaultItemIdentifiers = ids
        liveItemsSignature = ids.map { $0.rawValue }
        if preview {
            store.statusMessage = L10n.t("Idle animation preview active (tap Touch Bar to exit)", "Vista previa de animación de reposo activa (toca la Touch Bar para salir)")
        }
    }

    func exitIdleMode() {
        guard let store else { return }
        let wasPreview = store.isPreviewingIdle
        if wasPreview { store.isPreviewingIdle = false }
        guard inlineOverlay == .idle else { return }
        idleCanvasView?.stopAnimating()
        idleCanvasView = nil
        inlineOverlay = .none
        lastTouchBarInteraction = Date()
        let ids = buildIdentifierList(for: store)
        touchBar?.defaultItemIdentifiers = ids
        liveItemsSignature = ids.map { $0.rawValue }
        refreshWidgetsUI(store: store)
        if wasPreview {
            store.statusMessage = L10n.t("Touch Bar live · Profile “\(store.activeProfile?.name ?? "")”", "Touch Bar activa · Perfil «\(store.activeProfile?.name ?? "")»")
        }
    }

    func sync(from store: TouchBarStore, forceRePresent: Bool = false) {
        self.store = store
        if !lastMediaInfo.playing {
            lastMediaInfo = (false, L10n.t("Music", "Música"))
        }
        setupTrayToggle(force: forceRePresent)

        if !store.liveBarEnabled {
            dismiss()
            SystemTouchBarBridge.setControlStripPresence(identifier: trayIdentifier.rawValue, present: true)
            return
        }

        if store.isPreviewingIdle {
            inlineOverlay = .idle
        } else if inlineOverlay == .idle && !store.idleConfig.enabled {
            inlineOverlay = .none
        }

        let desiredPlacement: Int64 = store.keepControlStripOnRight ? 0 : 1
        let newIDs = buildIdentifierList(for: store)
        let newSig = newIDs.map { $0.rawValue }

        if !forceRePresent, touchBar != nil, currentPlacement == desiredPlacement, newSig == liveItemsSignature {
            if inlineOverlay == .idle {
                idleCanvasView?.config = store.idleConfig
                idleCanvasView?.batteryText = lastBatteryInfo.text
                idleCanvasView?.brightnessFactor = store.touchBarBrightness
                return
            }
            if inlineOverlay == .brightness {
                refreshBrightnessOverlayUI(store: store)
                return
            }
            if let p = store.activeProfile, let pBtn = profileButton {
                pBtn.apply(item: p.buttonModel(barTheme: store.barTheme), brightness: store.touchBarBrightness)
            }
            for item in store.currentButtons where item.enabled {
                if let btn = liveButtons[item.id] {
                    btn.apply(item: item, brightness: store.touchBarBrightness)
                    let captured = item.id
                    btn.onTap = { [weak self, weak store] in
                        self?.markUserInteraction()
                        store?.executeButton(captured)
                    }
                }
            }
            refreshWidgetsUI(store: store)
            return
        }

        let hadExisting = (touchBar != nil)
        if let existing = touchBar {
            SystemTouchBarBridge.dismiss(existing)
            touchBar = nil
        }
        clearWidgetRefs()

        let presentNow: @MainActor () -> Void = { [weak self, weak store] in
            guard let self, let store, store.liveBarEnabled else { return }
            let bar = NSTouchBar()
            bar.delegate = self
            bar.defaultItemIdentifiers = newIDs
            self.touchBar = bar
            self.currentPlacement = desiredPlacement
            self.liveItemsSignature = newSig

            SystemTouchBarBridge.setShowsCloseBoxWhenFrontMost(store.keepControlStripOnRight)
            SystemTouchBarBridge.present(bar, placement: desiredPlacement, identifier: trayIdentifier.rawValue)
            self.startTimers()
            self.refreshAsyncTelemetry()
        }

        if hadExisting {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                Task { @MainActor in presentNow() }
            }
        } else {
            presentNow()
        }
    }

    func dismiss() {
        fastTimer?.invalidate(); fastTimer = nil
        slowTimer?.invalidate(); slowTimer = nil
        idleTimer?.invalidate(); idleTimer = nil
        inlineOverlay = .none
        idleCanvasView?.stopAnimating()
        idleCanvasView = nil
        if let existing = touchBar {
            SystemTouchBarBridge.dismiss(existing)
            touchBar = nil
        }
        currentPlacement = nil
        liveItemsSignature.removeAll()
        clearWidgetRefs()
    }

    private func clearWidgetRefs() {
        liveButtons.removeAll()
        rightButtons.removeAll()
        mediaMarqueeViews.values.forEach { $0.stopTimer() }
        mediaMarqueeViews.removeAll()
        profileButton = nil
        volSliderItem = nil
        brtSliderItem = nil
        overlayBackBtn = nil
        brtScreenBtn = nil
        brtBarBtn = nil
        brtKbBtn = nil
        idleCanvasView?.stopAnimating()
        idleCanvasView = nil
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        guard let store else { return nil }

        let dim = store.touchBarBrightness
        let pillBg = (store.barTheme.isLight ? NSColor(srgbRed: 0.93, green: 0.94, blue: 0.96, alpha: 1.0) : NSColor(white: 0.20, alpha: 1.0)).oledDimmed(by: dim)
        let pillFg = store.barTheme.isLight ? NSColor(white: 0.08, alpha: 1.0) : NSColor.white.oledDimmed(by: max(0.28, dim))

        // 0. Idle Animation Canvas (Full-width smooth animation)
        if identifier == idleCanvasID {
            let item = NSCustomTouchBarItem(identifier: identifier)
            let canvas = IdleAnimationTouchBarView(config: store.idleConfig) { [weak self] in
                self?.exitIdleMode()
            }
            canvas.translatesAutoresizingMaskIntoConstraints = false
            canvas.batteryText = lastBatteryInfo.text
            canvas.clockFormat = store.clockFormat
            canvas.brightnessFactor = store.touchBarBrightness
            let targetWidth: CGFloat = store.keepControlStripOnRight ? 685 : 1004
            let wc = canvas.widthAnchor.constraint(equalToConstant: targetWidth)
            wc.priority = .defaultHigh
            NSLayoutConstraint.activate([
                wc,
                canvas.heightAnchor.constraint(equalToConstant: 30)
            ])
            idleCanvasView = canvas
            item.view = canvas
            return item
        }

        // 1. Profile Switcher Pill
        if identifier == profileBtnID {
            let item = NSCustomTouchBarItem(identifier: identifier)
            let model = store.activeProfile?.buttonModel(barTheme: store.barTheme) ?? StudioButtonItem(
                title: L10n.t("Profile", "Perfil"),
                color: store.barTheme.isLight ? RGBAColor(r: 0.85, g: 0.89, b: 0.98) : RGBAColor(r: 0.24, g: 0.28, b: 0.38),
                sfSymbol: "square.stack.3d.up",
                iconOnly: false,
                width: 86
            )
            let btn = ActionTouchButton(item: model, brightness: dim) { [weak self, weak store] in
                self?.markUserInteraction()
                store?.cycleNextProfile()
            }
            profileButton = btn
            item.view = btn
            return item
        }

        // 2. Inline Slider Back Button + Volume & 3-Mode Brightness Sliders
        if identifier == sliderBackID {
            let item = NSCustomTouchBarItem(identifier: identifier)
            let backBtn = NSButton(title: "", target: self, action: #selector(closeInlineSlider))
            backBtn.translatesAutoresizingMaskIntoConstraints = false
            backBtn.bezelStyle = .rounded
            NSLayoutConstraint.activate([
                backBtn.widthAnchor.constraint(equalToConstant: 68),
                backBtn.heightAnchor.constraint(equalToConstant: 30)
            ])
            overlayBackBtn = backBtn
            styleSymbolButton(backBtn, symbol: "chevron.left", text: L10n.t("Back", "Volver"), bg: pillBg, fg: pillFg, symSize: 12)
            item.view = backBtn
            return item
        }

        if identifier == volSliderID {
            let sliderItem = NSSliderTouchBarItem(identifier: identifier)
            sliderItem.label = L10n.t("Volume", "Volumen")
            sliderItem.slider.minValue = 0.0
            sliderItem.slider.maxValue = 1.0
            sliderItem.slider.doubleValue = Double(SystemTouchBarBridge.getCoreAudioOutputVolume())
            sliderItem.minimumValueAccessory = NSSliderAccessory(image: Self.sfImage("speaker.slash", size: 13) ?? NSImage())
            sliderItem.maximumValueAccessory = NSSliderAccessory(image: Self.sfImage("speaker.wave.3", size: 13) ?? NSImage())
            sliderItem.target = self
            sliderItem.action = #selector(onVolumeSliderChanged(_:))
            volSliderItem = sliderItem
            return sliderItem
        }

        if identifier == brtModeScreenID || identifier == brtModeBarID || identifier == brtModeKbID {
            let item = NSCustomTouchBarItem(identifier: identifier)
            let compactMode = store.keepControlStripOnRight
            let btn: NSButton
            let w: CGFloat
            if identifier == brtModeScreenID {
                btn = NSButton(title: "", target: self, action: #selector(selectBrightnessScreen))
                w = compactMode ? 42 : 82
                brtScreenBtn = btn
            } else if identifier == brtModeBarID {
                btn = NSButton(title: "", target: self, action: #selector(selectBrightnessBar))
                w = compactMode ? 42 : 76
                brtBarBtn = btn
            } else {
                btn = NSButton(title: "", target: self, action: #selector(selectBrightnessKeyboard))
                w = compactMode ? 42 : 82
                brtKbBtn = btn
            }
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.bezelStyle = .rounded
            NSLayoutConstraint.activate([
                btn.widthAnchor.constraint(equalToConstant: w),
                btn.heightAnchor.constraint(equalToConstant: 30)
            ])
            item.view = btn
            refreshBrightnessOverlayUI(store: store)
            return item
        }

        if identifier == brtSliderID {
            let sliderItem = NSSliderTouchBarItem(identifier: identifier)
            sliderItem.target = self
            sliderItem.action = #selector(onBrightnessSliderChanged(_:))
            brtSliderItem = sliderItem
            configureBrightnessSliderForCurrentTarget(store: store)
            return sliderItem
        }

        // 2b. Inline Clipboard History Picker slots
        let clipPrefix = "com.cristian.tb.clip."
        if identifier.rawValue.hasPrefix(clipPrefix) {
            let id = UUID(uuidString: String(identifier.rawValue.dropFirst(clipPrefix.count)))
            let item = NSCustomTouchBarItem(identifier: identifier)
            let slotW: CGFloat = store.keepControlStripOnRight ? 146 : 220
            let btn = RightActionButton(width: slotW) { [weak self, weak store] in
                self?.closeClipboard()
                if let id { store?.copyClipboardEntry(id, andPaste: true) }
            }
            if let entry = store.clipboardHistory.first(where: { $0.id == id }) {
                let raw = entry.text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
                let preview = raw.count > 24 ? String(raw.prefix(23)) + "…" : raw
                styleSymbolButton(btn, symbol: "doc.on.clipboard", text: preview, bg: pillBg, fg: pillFg, symSize: 11.5)
            } else {
                styleSymbolButton(btn, symbol: "doc.on.clipboard", text: L10n.t("Empty history", "Historial vacío"), bg: pillBg, fg: pillFg, symSize: 11.5)
            }
            item.view = btn
            return item
        }

        // 2c. Inline Mini-ToDo Picker slots (1 tap completes task!)
        let todoPrefix = "com.cristian.tb.todo."
        if identifier.rawValue.hasPrefix(todoPrefix), let idx = Int(identifier.rawValue.dropFirst(todoPrefix.count)) {
            let item = NSCustomTouchBarItem(identifier: identifier)
            let pending = store.miniApps.todos.filter { !$0.done }
            let slotW: CGFloat = store.keepControlStripOnRight ? 146 : 220
            let btn = RightActionButton(width: slotW) { [weak self, weak store] in
                guard let self, let store else { return }
                self.markUserInteraction()
                let curPending = store.miniApps.todos.filter { !$0.done }
                if curPending.indices.contains(idx) {
                    store.toggleTodo(id: curPending[idx].id)
                    store.playSystemSound("Pop")
                    self.openTodoOverlay()
                } else {
                    self.closeInlineSlider()
                }
            }
            if pending.indices.contains(idx) {
                let t = pending[idx].title
                let preview = t.count > 24 ? String(t.prefix(23)) + "…" : t
                let todoBg = NSColor(srgbRed: 0.49, green: 0.91, blue: 0.67, alpha: 1.0).oledDimmed(by: dim)
                styleSymbolButton(btn, symbol: "circle", text: preview, bg: todoBg, fg: NSColor(white: 0.08, alpha: 0.96), symSize: 11.5)
            } else {
                styleSymbolButton(btn, symbol: "checkmark.circle.fill", text: L10n.t("All done!", "¡Todo listo!"), bg: pillBg, fg: pillFg, symSize: 12)
            }
            item.view = btn
            return item
        }

        // 3. Customizable Right-Side Fixed Widgets & Buttons
        let rightPrefix = "com.cristian.tb.right."
        if identifier.rawValue.hasPrefix(rightPrefix) {
            let uuidStr = String(identifier.rawValue.dropFirst(rightPrefix.count))
            guard let uuid = UUID(uuidString: uuidStr),
                  let widget = store.rightWidgets.first(where: { $0.id == uuid }) else { return nil }
            let item = NSCustomTouchBarItem(identifier: identifier)
            if widget.kind == .media {
                let marquee = MarqueeMediaTouchView(width: CGFloat(widget.width)) { [weak self, weak store] in
                    self?.markUserInteraction()
                    guard let store, let latest = store.rightWidgets.first(where: { $0.id == uuid }) else { return }
                    self?.handleRightWidgetTap(latest, store: store)
                }
                mediaMarqueeViews[uuid] = marquee
                applyMediaMarqueeStyle(marquee, widget: widget, store: store)
                item.view = marquee
                return item
            }
            let btn = RightActionButton(width: CGFloat(widget.width)) { [weak self, weak store] in
                self?.markUserInteraction()
                guard let store, let latest = store.rightWidgets.first(where: { $0.id == uuid }) else { return }
                self?.handleRightWidgetTap(latest, store: store)
            }
            rightButtons[uuid] = btn
            applyRightWidgetStyle(btn, widget: widget, store: store)
            item.view = btn
            return item
        }

        // 4. User Profile Buttons (Left Side)
        let prefix = "com.cristian.tb.btn."
        guard identifier.rawValue.hasPrefix(prefix) else { return nil }
        let uuidStr = String(identifier.rawValue.dropFirst(prefix.count))
        guard let uuid = UUID(uuidString: uuidStr),
              let model = store.currentButtons.first(where: { $0.id == uuid }) else { return nil }

        let customItem = NSCustomTouchBarItem(identifier: identifier)
        let captured = model.id
        let btn = ActionTouchButton(item: model, brightness: dim) { [weak self, weak store] in
            self?.markUserInteraction()
            store?.executeButton(captured)
        }
        liveButtons[uuid] = btn
        customItem.view = btn
        return customItem
    }

    // MARK: - Right-Side Widget Styling & Actions

    private func resolveRightColors(for widget: RightWidgetItem, store: TouchBarStore, overrideBg: NSColor? = nil, overrideFg: NSColor? = nil) -> (bg: NSColor, fg: NSColor) {
        let dim = store.touchBarBrightness
        if let ob = overrideBg {
            let fgBase = overrideFg ?? NSColor.white
            return (ob.oledDimmed(by: dim), fgBase.oledDimmed(by: max(0.28, dim)))
        }
        if widget.useCustomColor {
            let fg: NSColor = widget.customColor.prefersDarkText
                ? NSColor(white: 0.08, alpha: 0.96)
                : NSColor.white.oledDimmed(by: max(0.28, dim))
            return (widget.customColor.nsColor.oledDimmed(by: dim), fg)
        }
        if widget.kind == .close {
            let closeBg = (store.barTheme.isLight ? NSColor(srgbRed: 0.86, green: 0.87, blue: 0.90, alpha: 1.0) : NSColor(white: 0.25, alpha: 1.0)).oledDimmed(by: dim)
            let closeFg = store.barTheme.isLight ? NSColor(white: 0.08, alpha: 1.0) : NSColor.white.oledDimmed(by: max(0.28, dim))
            return (closeBg, closeFg)
        }
        let pillBg = (store.barTheme.isLight ? NSColor(srgbRed: 0.93, green: 0.94, blue: 0.96, alpha: 1.0) : NSColor(white: 0.20, alpha: 1.0)).oledDimmed(by: dim)
        let pillFg = store.barTheme.isLight ? NSColor(white: 0.08, alpha: 1.0) : NSColor.white.oledDimmed(by: max(0.28, dim))
        return (pillBg, pillFg)
    }

    private func applyRightWidgetStyle(_ btn: RightActionButton, widget: RightWidgetItem, store: TouchBarStore) {
        btn.widthConstraint?.constant = CGFloat(max(30, min(180, widget.width)))

        switch widget.kind {
        case .mic:
            let dim = store.touchBarBrightness
            let symbol: String
            let background: NSColor
            switch microphone.state {
            case .unknown:
                symbol = "questionmark.circle"
                background = .systemGray
            case .pending:
                symbol = "hourglass"
                background = .systemOrange
            case .verified(let reading):
                switch reading.control {
                case .mute(true):
                    symbol = "mic.slash.fill"
                    background = .systemRed
                case .gain(0):
                    symbol = "0.circle.fill"
                    background = .systemRed
                default:
                    symbol = widget.customSFSymbol.isEmpty ? "mic.fill" : widget.customSFSymbol
                    background = widget.useCustomColor ? widget.customColor.nsColor : .systemGreen
                }
            }
            let bg = background.usingColorSpace(.sRGB) ?? .gray
            styleSymbolButton(btn, symbol: symbol, text: nil, bg: bg.oledDimmed(by: dim),
                              fg: NSColor.white.oledDimmed(by: max(0.28, dim)), symSize: 13.5)

        case .volume:
            let (bg, fg) = resolveRightColors(for: widget, store: store)
            styleSymbolButton(btn, symbol: widget.effectiveSymbol, text: nil, bg: bg, fg: fg, symSize: 13.5)

        case .brightness:
            let (bg, fg) = resolveRightColors(for: widget, store: store)
            styleSymbolButton(btn, symbol: widget.effectiveSymbol, text: nil, bg: bg, fg: fg, symSize: 14.5)

        case .battery:
            let (bg, fg) = resolveRightColors(for: widget, store: store)
            let info = lastBatteryInfo
            let sym: String
            let tint: NSColor
            if !widget.customSFSymbol.isEmpty {
                sym = widget.customSFSymbol
                tint = fg
            } else if info.charging {
                sym = "battery.100percent.bolt"
                tint = NSColor(srgbRed: 0.16, green: 0.72, blue: 0.34, alpha: 1.0)
            } else if info.percent <= 20 {
                sym = "battery.25percent"
                tint = NSColor(srgbRed: 0.95, green: 0.26, blue: 0.22, alpha: 1.0)
            } else if info.percent <= 55 {
                sym = "battery.50percent"
                tint = fg
            } else if info.percent <= 85 {
                sym = "battery.75percent"
                tint = fg
            } else {
                sym = "battery.100percent"
                tint = fg
            }
            styleSymbolButton(btn, symbol: sym, text: widget.iconOnly ? nil : info.text, bg: bg, fg: fg, symSize: 13.5, iconTint: tint)

        case .clock:
            let (bg, fg) = resolveRightColors(for: widget, store: store)
            let clk = store.clockFormat.formatted()
            if widget.iconOnly {
                btn.bezelColor = bg
                btn.image = nil
                btn.imagePosition = .noImage
                let attrs: [NSAttributedString.Key: Any] = [
                    .foregroundColor: fg,
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
                ]
                btn.attributedTitle = NSAttributedString(string: clk, attributes: attrs)
            } else {
                styleSymbolButton(btn, symbol: widget.effectiveSymbol, text: clk, bg: bg, fg: fg, symSize: 12)
            }

        case .media:
            let (bg, fg) = resolveRightColors(for: widget, store: store)
            let sym = !widget.customSFSymbol.isEmpty ? widget.customSFSymbol : (lastMediaInfo.playing ? "music.note" : "play.fill")
            styleSymbolButton(btn, symbol: sym, text: widget.iconOnly ? nil : lastMediaInfo.title, bg: bg, fg: fg, symSize: 12.5)

        case .cpu:
            let (bg, fg) = resolveRightColors(for: widget, store: store)
            styleSymbolButton(btn, symbol: widget.effectiveSymbol, text: lastCPUString, bg: bg, fg: fg, symSize: 12.5)

        case .pomodoro:
            let dim = store.touchBarBrightness
            let (bg, fg): (NSColor, NSColor)
            if store.pomoAlertFlash {
                bg = NSColor(srgbRed: 1.0, green: 0.72, blue: 0.18, alpha: 1.0).oledDimmed(by: dim)
                fg = NSColor(white: 0.08, alpha: 0.96)
            } else if store.pomoRunning {
                let activeCol = store.pomoIsBreak
                    ? NSColor(srgbRed: 0.24, green: 0.78, blue: 0.44, alpha: 1.0)
                    : NSColor(srgbRed: 0.98, green: 0.38, blue: 0.34, alpha: 1.0)
                bg = activeCol.oledDimmed(by: dim)
                fg = NSColor.white.oledDimmed(by: max(0.28, dim))
            } else {
                (bg, fg) = resolveRightColors(for: widget, store: store)
            }
            styleSymbolButton(btn, symbol: widget.effectiveSymbol, text: store.formattedPomo(), bg: bg, fg: fg, symSize: 12.5)

        case .caffeine:
            let dim = store.touchBarBrightness
            let (bg, fg): (NSColor, NSColor) = store.caffeineActive
                ? (NSColor(srgbRed: 1.0, green: 0.70, blue: 0.24, alpha: 1.0).oledDimmed(by: dim), NSColor(white: 0.08, alpha: 0.96))
                : resolveRightColors(for: widget, store: store)
            styleSymbolButton(btn, symbol: widget.effectiveSymbol, text: nil, bg: bg, fg: fg, symSize: 13.5)

        case .stopwatch:
            let dim = store.touchBarBrightness
            let (bg, fg): (NSColor, NSColor) = store.stopwatchRunning
                ? (NSColor(srgbRed: 0.24, green: 0.64, blue: 1.0, alpha: 1.0).oledDimmed(by: dim), NSColor.white.oledDimmed(by: max(0.28, dim)))
                : resolveRightColors(for: widget, store: store)
            styleSymbolButton(btn, symbol: widget.effectiveSymbol, text: store.formattedStopwatch(), bg: bg, fg: fg, symSize: 12)

        case .clipboard:
            let (bg, fg) = resolveRightColors(for: widget, store: store)
            styleSymbolButton(btn, symbol: widget.effectiveSymbol, text: nil, bg: bg, fg: fg, symSize: 13)

        case .todo:
            let (bg, fg) = resolveRightColors(for: widget, store: store)
            styleSymbolButton(btn, symbol: widget.effectiveSymbol, text: widget.iconOnly ? nil : store.topActiveTodoTitle(), bg: bg, fg: fg, symSize: 12)

        case .weather:
            let (bg, fg) = resolveRightColors(for: widget, store: store)
            let sym = widget.customSFSymbol.isEmpty ? store.weatherSymbol : widget.customSFSymbol
            if widget.iconOnly {
                btn.bezelColor = bg
                btn.image = nil
                btn.imagePosition = .noImage
                let attrs: [NSAttributedString.Key: Any] = [
                    .foregroundColor: fg,
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
                ]
                btn.attributedTitle = NSAttributedString(string: store.weatherTemp, attributes: attrs)
            } else {
                styleSymbolButton(btn, symbol: sym, text: store.weatherTemp, bg: bg, fg: fg, symSize: 13)
            }

        case .close:
            let (bg, fg) = resolveRightColors(for: widget, store: store)
            styleSymbolButton(btn, symbol: widget.effectiveSymbol, text: nil, bg: bg, fg: fg, symSize: 12.5)

        case .autocorrect, .screenshot, .lock, .pinnedApp, .pinnedScript:
            let (bg, fg) = resolveRightColors(for: widget, store: store)
            btn.bezelColor = bg
            let iconSide: CGFloat = widget.iconOnly ? 20 : 16
            if let data = widget.customIconData, let resized = IconHelper.resizedImage(from: data, size: iconSide, brightness: store.touchBarBrightness) {
                btn.image = resized
                btn.contentTintColor = nil
            } else if let img = Self.sfImage(widget.effectiveSymbol, size: widget.iconOnly ? 13.5 : 12, weight: .semibold) {
                btn.image = img
                btn.contentTintColor = fg
            }
            if widget.iconOnly {
                btn.title = ""
                btn.attributedTitle = NSAttributedString(string: "")
                btn.imagePosition = .imageOnly
            } else {
                let attrs: [NSAttributedString.Key: Any] = [
                    .foregroundColor: fg,
                    .font: NSFont.systemFont(ofSize: 12, weight: .semibold)
                ]
                btn.attributedTitle = NSAttributedString(string: " " + widget.displayTitle, attributes: attrs)
                btn.imagePosition = .imageLeading
            }
        }
    }

    func handleRightWidgetTap(_ widget: RightWidgetItem, store: TouchBarStore) {
        switch widget.kind {
        case .mic:
            toggleMicLive()
        case .volume:
            openVolumeSlider()
        case .brightness:
            openBrightnessSlider()
        case .battery, .cpu:
            openActivityMonitor()
        case .clock:
            openCalendar()
        case .media:
            togglePlayPause()
        case .pomodoro:
            store.pomoToggleStartPause()
            refreshWidgetsUI(store: store)
        case .caffeine:
            store.toggleCaffeine()
            refreshWidgetsUI(store: store)
        case .stopwatch:
            store.stopwatchToggle()
            refreshWidgetsUI(store: store)
        case .clipboard:
            openClipboardOverlay()
        case .todo:
            openTodoOverlay()
        case .weather:
            store.refreshWeather(notifyStatus: true)
        case .close:
            store.liveBarEnabled = false
            store.syncLiveBar(forceRePresent: true)
        case .autocorrect:
            if !AXIsProcessTrusted() {
                store.statusMessage = L10n.t("Accessibility permission required — enable it in System", "Falta permiso de Accesibilidad — actívalo en Sistema")
                store.openAccessibilitySettings()
                return
            }
            AutocorrectHelper.runOnFocusedField { [weak store] msg in
                store?.statusMessage = msg
            }
        case .screenshot:
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app"), configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
        case .lock:
            SystemTouchBarBridge.lockScreenNow()
        case .pinnedApp:
            let appName = widget.targetValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !appName.isEmpty {
                let candidates = appName.hasPrefix("/") ? [appName] : [
                    "/Applications/\(appName).app", "/System/Applications/\(appName).app",
                    "/System/Applications/Utilities/\(appName).app",
                    FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/\(appName).app").path
                ]
                if let path = candidates.first(where: { FileManager.default.fileExists(atPath: $0) }) {
                    let cfg = NSWorkspace.OpenConfiguration(); cfg.activates = true
                    NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: cfg, completionHandler: nil)
                }
            }
        case .pinnedScript:
            if let current = store.rightWidgets.first(where: { $0.id == widget.id }),
               let action = ReviewableAction(current) {
                store.runReviewedAction(action)
            }
        }
    }

    private func toggleMicLive() {
        guard let store else { return }
        Task { @MainActor in
            await self.microphone.toggle(chooseGain: { name in
                let prompt = NSAlert()
                prompt.messageText = L10n.t("Choose input gain", "Elige la ganancia de entrada")
                prompt.informativeText = name
                let slider = NSSlider(value: 50, minValue: 1, maxValue: 100, target: nil, action: nil)
                slider.frame.size = NSSize(width: 240, height: 24)
                prompt.accessoryView = slider
                prompt.addButton(withTitle: L10n.t("Apply", "Aplicar"))
                prompt.addButton(withTitle: L10n.t("Cancel", "Cancelar"))
                NSApp.activate(ignoringOtherApps: true)
                return prompt.runModal() == .alertFirstButtonReturn ? slider.floatValue / 100 : nil
            }, pending: {
                store.statusMessage = L10n.t("Checking input…", "Verificando entrada…")
                self.refreshWidgetsUI(store: store)
            }, confirm: { reading in
                store.statusMessage = reading.status
                NotificationHelper.shared.post(title: "TouchBar Studio", body: reading.status,
                                               identifier: "com.cristian.touchbar-studio.mic")
            }, failure: {
                store.statusMessage = L10n.t("Input change not confirmed", "Cambio de entrada sin confirmar")
            })
            self.refreshWidgetsUI(store: store)
        }
    }

    @objc private func openVolumeSlider() {
        guard let store else { return }
        markUserInteraction()
        inlineOverlay = .volume
        let ids = buildIdentifierList(for: store)
        touchBar?.defaultItemIdentifiers = ids
        liveItemsSignature = ids.map { $0.rawValue }
    }

    @objc private func openBrightnessSlider() {
        guard let store else { return }
        markUserInteraction()
        inlineOverlay = .brightness
        let ids = buildIdentifierList(for: store)
        touchBar?.defaultItemIdentifiers = ids
        liveItemsSignature = ids.map { $0.rawValue }
        refreshBrightnessOverlayUI(store: store)
        configureBrightnessSliderForCurrentTarget(store: store)
    }

    func closeClipboard() {
        if inlineOverlay == .clipboard { closeInlineSlider() }
    }

    func openClipboardOverlay() {
        guard let store else { return }
        guard store.clipboard.enabled else {
            store.statusMessage = L10n.t("Enable history in Mini-Apps", "Activa el historial en Mini-Apps")
            return
        }
        markUserInteraction()
        store.pollClipboardIfNeeded()
        inlineOverlay = .clipboard
        let ids = buildIdentifierList(for: store)
        touchBar?.defaultItemIdentifiers = ids
        liveItemsSignature = ids.map { $0.rawValue }
    }

    func openTodoOverlay() {
        guard let store else { return }
        markUserInteraction()
        inlineOverlay = .todo
        let ids = buildIdentifierList(for: store)
        touchBar?.defaultItemIdentifiers = ids
        liveItemsSignature = ids.map { $0.rawValue }
    }

    @objc private func selectBrightnessScreen() {
        guard let store else { return }
        markUserInteraction()
        brightnessTarget = .screen
        refreshBrightnessOverlayUI(store: store)
        configureBrightnessSliderForCurrentTarget(store: store)
    }

    @objc private func selectBrightnessBar() {
        guard let store else { return }
        markUserInteraction()
        brightnessTarget = .touchBar
        refreshBrightnessOverlayUI(store: store)
        configureBrightnessSliderForCurrentTarget(store: store)
    }

    @objc private func selectBrightnessKeyboard() {
        guard let store else { return }
        markUserInteraction()
        brightnessTarget = .keyboard
        refreshBrightnessOverlayUI(store: store)
        configureBrightnessSliderForCurrentTarget(store: store)
    }

    private func refreshBrightnessOverlayUI(store: TouchBarStore) {
        let dim = store.touchBarBrightness
        let compactMode = store.keepControlStripOnRight
        let inactiveBg = (store.barTheme.isLight ? NSColor(srgbRed: 0.90, green: 0.91, blue: 0.94, alpha: 1.0) : NSColor(white: 0.20, alpha: 1.0)).oledDimmed(by: dim)
        let inactiveFg = store.barTheme.isLight ? NSColor(white: 0.10, alpha: 1.0) : NSColor.white.oledDimmed(by: max(0.28, dim))
        let activeBg = NSColor(srgbRed: 0.24, green: 0.62, blue: 1.0, alpha: 1.0).oledDimmed(by: dim)
        let activeFg = NSColor.white.oledDimmed(by: max(0.32, dim))

        if let back = overlayBackBtn {
            styleSymbolButton(back, symbol: "chevron.left", text: L10n.t("Back", "Volver"), bg: inactiveBg, fg: inactiveFg, symSize: 12)
        }
        if let b = brtScreenBtn {
            let on = (brightnessTarget == .screen)
            styleSymbolButton(b, symbol: "display", text: compactMode ? nil : L10n.t("Display", "Pantalla"), bg: on ? activeBg : inactiveBg, fg: on ? activeFg : inactiveFg, symSize: 12)
        }
        if let b = brtBarBtn {
            let on = (brightnessTarget == .touchBar)
            styleSymbolButton(b, symbol: "sparkles", text: compactMode ? nil : L10n.t("Bar", "Barra"), bg: on ? activeBg : inactiveBg, fg: on ? activeFg : inactiveFg, symSize: 12)
        }
        if let b = brtKbBtn {
            let on = (brightnessTarget == .keyboard)
            styleSymbolButton(b, symbol: "keyboard", text: compactMode ? nil : L10n.t("Keyboard", "Teclado"), bg: on ? activeBg : inactiveBg, fg: on ? activeFg : inactiveFg, symSize: 12)
        }
    }

    private func configureBrightnessSliderForCurrentTarget(store: TouchBarStore) {
        guard let sliderItem = brtSliderItem else { return }
        switch brightnessTarget {
        case .screen:
            sliderItem.label = nil
            sliderItem.slider.minValue = 0.02
            sliderItem.slider.maxValue = 1.0
            sliderItem.slider.doubleValue = Double(SystemTouchBarBridge.getMainDisplayBrightness())
            sliderItem.minimumValueAccessory = NSSliderAccessory(image: Self.sfImage("sun.min", size: 13) ?? NSImage())
            sliderItem.maximumValueAccessory = NSSliderAccessory(image: Self.sfImage("sun.max", size: 14) ?? NSImage())
        case .touchBar:
            sliderItem.label = nil
            sliderItem.slider.minValue = 0.15
            sliderItem.slider.maxValue = 1.0
            sliderItem.slider.doubleValue = store.touchBarBrightness
            sliderItem.minimumValueAccessory = NSSliderAccessory(image: Self.sfImage("sun.min", size: 13) ?? NSImage())
            sliderItem.maximumValueAccessory = NSSliderAccessory(image: Self.sfImage("sun.max.fill", size: 14) ?? NSImage())
        case .keyboard:
            sliderItem.label = nil
            sliderItem.slider.minValue = 0.0
            sliderItem.slider.maxValue = 1.0
            sliderItem.slider.doubleValue = Double(SystemTouchBarBridge.getKeyboardBrightness())
            sliderItem.minimumValueAccessory = NSSliderAccessory(image: Self.sfImage("light.min", size: 13) ?? NSImage())
            sliderItem.maximumValueAccessory = NSSliderAccessory(image: Self.sfImage("light.max", size: 14) ?? NSImage())
        }
    }

    @objc private func closeInlineSlider() {
        guard let store else { return }
        markUserInteraction()
        inlineOverlay = .none
        let ids = buildIdentifierList(for: store)
        touchBar?.defaultItemIdentifiers = ids
        liveItemsSignature = ids.map { $0.rawValue }
        if let p = store.activeProfile, let pBtn = profileButton {
            pBtn.apply(item: p.buttonModel(barTheme: store.barTheme), brightness: store.touchBarBrightness)
        }
        for item in store.currentButtons where item.enabled {
            liveButtons[item.id]?.apply(item: item, brightness: store.touchBarBrightness)
        }
        refreshWidgetsUI(store: store)
    }

    @objc private func onVolumeSliderChanged(_ sender: NSSliderTouchBarItem) {
        markUserInteraction()
        SystemTouchBarBridge.setCoreAudioOutputVolume(Float(sender.slider.doubleValue))
    }

    @objc private func onBrightnessSliderChanged(_ sender: NSSliderTouchBarItem) {
        markUserInteraction()
        let v = sender.slider.doubleValue
        switch brightnessTarget {
        case .screen:
            SystemTouchBarBridge.setMainDisplayBrightness(Float(v))
        case .touchBar:
            guard let store else { return }
            store.touchBarBrightness = max(0.15, min(1.0, v))
            store.scheduleSave()
            refreshBrightnessOverlayUI(store: store)
        case .keyboard:
            SystemTouchBarBridge.setKeyboardBrightness(Float(v))
        }
    }

    @objc private func togglePlayPause() {
        DispatchQueue.global(qos: .userInitiated).async {
            let script = """
if application "Spotify" is running then
    tell application "Spotify" to playpause
else if application "Music" is running then
    tell application "Music" to playpause
else
    tell application "Music" to play
end if
"""
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", script]
            try? p.run()
        }
    }

    @objc private func openActivityMonitor() {
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"), configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }

    @objc private func openCalendar() {
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/Calendar.app"), configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }

    @objc private func handlePomoTap() {
        if pomoRunning {
            pomoRunning = false
            pomoSecondsLeft = 25 * 60
        } else {
            pomoRunning = true
            if pomoSecondsLeft <= 0 { pomoSecondsLeft = 25 * 60 }
        }
        if let store { refreshWidgetsUI(store: store) }
    }

    private func formatPomo() -> String {
        let m = pomoSecondsLeft / 60
        let s = pomoSecondsLeft % 60
        return String(format: "%02d:%02d", m, s)
    }

    private static func sfImage(_ name: String, size: CGFloat, weight: NSFont.Weight = .medium) -> NSImage? {
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { return nil }
        let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
        let img = (base.withSymbolConfiguration(cfg) ?? base).copy() as! NSImage
        img.isTemplate = true
        return img
    }

    private func styleSymbolButton(_ btn: NSButton, symbol: String, text: String?, bg: NSColor, fg: NSColor, symSize: CGFloat, iconTint: NSColor? = nil) {
        btn.bezelColor = bg
        if let img = Self.sfImage(symbol, size: symSize) {
            btn.image = img
            btn.contentTintColor = iconTint ?? fg
        }
        if let text, !text.isEmpty {
            let attrs: [NSAttributedString.Key: Any] = [
                .foregroundColor: fg,
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
            ]
            btn.attributedTitle = NSAttributedString(string: " " + text, attributes: attrs)
            btn.imagePosition = .imageLeading
        } else {
            btn.title = ""
            btn.attributedTitle = NSAttributedString(string: "")
            btn.imagePosition = .imageOnly
        }
    }

    private func applyMediaMarqueeStyle(_ view: MarqueeMediaTouchView, widget: RightWidgetItem, store: TouchBarStore) {
        let (bg, fg) = resolveRightColors(for: widget, store: store)
        let sym = !widget.customSFSymbol.isEmpty ? widget.customSFSymbol : (lastMediaInfo.playing ? "music.note" : "play.fill")
        view.configure(
            width: CGFloat(widget.width),
            title: lastMediaInfo.title,
            playing: lastMediaInfo.playing,
            iconOnly: widget.iconOnly,
            symbol: sym,
            bg: bg,
            fg: fg
        )
    }

    func refreshWidgetsUI(store: TouchBarStore) {
        lastClockText = store.clockFormat.formatted()
        for w in activeRightWidgets(for: store) {
            if w.kind == .media, let mv = mediaMarqueeViews[w.id] {
                applyMediaMarqueeStyle(mv, widget: w, store: store)
            } else if let btn = rightButtons[w.id] {
                applyRightWidgetStyle(btn, widget: w, store: store)
            }
        }
    }

    private func startTimers() {
        fastTimer?.invalidate()
        slowTimer?.invalidate()
        idleTimer?.invalidate()

        // 1-second timer for Pomodoro Pro, Stopwatch, Caffeine countdown, live Clock & Clipboard monitor
        fastTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let store = self.store else { return }
                var needsBarRefresh = store.tickOneSecond()
                let nowClk = store.clockFormat.formatted()
                if nowClk != self.lastClockText {
                    self.lastClockText = nowClk
                    needsBarRefresh = true
                }
                if needsBarRefresh && self.inlineOverlay == .none {
                    self.refreshWidgetsUI(store: store)
                }
            }
        }

        // 6-second telemetry timer (CPU, Media, Battery, Mic state, Clock)
        slowTimer = Timer.scheduledTimer(withTimeInterval: 6.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshAsyncTelemetry() }
        }

        // 0.35-second idle animation monitor (lightweight CGEventSource check)
        idleTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkIdleState() }
        }
    }

    private func checkIdleState() {
        guard let store, store.liveBarEnabled, !isDisplayAsleep else { return }

        // If user is explicitly previewing the idle animation from the app, keep it visible until they tap Touch Bar or toggle off
        if store.isPreviewingIdle {
            if inlineOverlay != .idle { enterIdleMode(preview: true) }
            return
        }

        guard store.idleConfig.enabled else {
            if inlineOverlay == .idle { exitIdleMode() }
            return
        }

        let sysIdle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        let tbIdle = Date().timeIntervalSince(lastTouchBarInteraction)
        let effectiveIdle = min(sysIdle, tbIdle)

        if inlineOverlay == .idle {
            if effectiveIdle < 0.75 {
                exitIdleMode()
            }
        } else if inlineOverlay == .none {
            if effectiveIdle >= Double(max(10, store.idleConfig.timeoutSeconds)) {
                enterIdleMode(preview: false)
            }
        }
    }

    private func refreshAsyncTelemetry() {
        guard let store else { return }
        let activeKinds = Set(activeRightWidgets(for: store).map { $0.kind })
        let wantCPU = activeKinds.contains(.cpu)
        let wantMedia = activeKinds.contains(.media)
        if activeKinds.contains(.mic) { microphone.refresh() }
        let wantBatt = activeKinds.contains(.battery) || store.idleConfig.enabled

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let cpuStr = wantCPU ? Self.readCPUUsage() : nil
            let mediaInfo = wantMedia ? Self.readNowPlaying() : nil
            let battInfo = wantBatt ? Self.currentBatteryInfo() : nil
            let clkStr = Self.currentClockText()

            Task { @MainActor in
                guard let self, let store = self.store else { return }
                if let c = cpuStr { self.lastCPUString = c }
                if let med = mediaInfo { self.lastMediaInfo = med }
                if let b = battInfo {
                    self.lastBatteryInfo = b
                    self.idleCanvasView?.batteryText = b.text
                }
                self.lastClockText = clkStr
                self.refreshWidgetsUI(store: store)
            }
        }
    }

    nonisolated static func currentClockText() -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: Date())
    }

    nonisolated static func currentBatteryInfo() -> (percent: Int, charging: Bool, text: String) {
        let out = runOutput("/usr/bin/pmset", ["-g", "batt"])
        let charging = out.contains("charging;") || out.contains("AC Power")
        if let r = out.range(of: #"\d+%"#, options: .regularExpression) {
            let txt = String(out[r])
            let pct = Int(txt.dropLast()) ?? 75
            return (pct, charging, txt)
        }
        return (75, false, "—")
    }

    nonisolated static func readOutputVolume() -> Int {
        Int(runOutput("/usr/bin/osascript", ["-e", "output volume of (get volume settings)"]).trimmingCharacters(in: .whitespacesAndNewlines)) ?? 50
    }

    nonisolated static func readCPUUsage() -> String {
        let out = runOutput("/bin/zsh", ["-c", "top -l 1 -n 0 | awk '/CPU usage/ {printf \"%.0f%%\", $3+$5}'"])
        let t = out.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "--%" : t
    }

    nonisolated static func readNowPlaying() -> (playing: Bool, title: String) {
        let script = """
if application "Spotify" is running then
    tell application "Spotify"
        if player state is playing then
            set tName to name of current track
            set tArtist to artist of current track
            if tArtist is not "" then
                return "PLAY|" & tName & " — " & tArtist
            else
                return "PLAY|" & tName
            end if
        end if
    end tell
end if
if application "Music" is running then
    tell application "Music"
        if player state is playing then
            set tName to name of current track
            set tArtist to artist of current track
            if tArtist is not "" then
                return "PLAY|" & tName & " — " & tArtist
            else
                return "PLAY|" & tName
            end if
        end if
    end tell
end if
return "PAUSE|Música"
"""
        let out = runOutput("/usr/bin/osascript", ["-e", script]).trimmingCharacters(in: .whitespacesAndNewlines)
        if out.hasPrefix("PLAY|") {
            let t = String(out.dropFirst(5)).trimmingCharacters(in: .whitespacesAndNewlines)
            return (true, t.isEmpty ? L10n.t("Playing", "Reproduciendo") : t)
        }
        return (false, L10n.t("Music", "Música"))
    }

    nonisolated private static func runOutput(_ path: String, _ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        try? p.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }
}

