import SwiftUI
import AppKit
import QuartzCore
import UniformTypeIdentifiers
import ObjectiveC
import CoreAudio
import AudioToolbox
import ApplicationServices

// MARK: - Private macOS Bridges (DFRFoundation + AppKit + DisplayServices)

enum SystemTouchBarBridge {
    private typealias ShowCloseBoxFn = @convention(c) (Bool) -> Void
    private typealias ControlStripPresenceFn = @convention(c) (CFString, Bool) -> Void
    private typealias PresentPlacementMsgSend = @convention(c) (AnyClass, Selector, NSTouchBar, Int64, NSString) -> Void
    private typealias DismissMsgSend = @convention(c) (AnyClass, Selector, NSTouchBar) -> Void
    private typealias AddTrayMsgSend = @convention(c) (AnyClass, Selector, NSTouchBarItem) -> Void
    private typealias DSGetBrtFn = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias DSSetBrtFn = @convention(c) (UInt32, Float) -> Int32

    private static let dfrHandle = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_LAZY)
    private static let dsHandle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static let loginHandle = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_LAZY)
    private static let cbHandle = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
    private static let kbClient: AnyObject? = {
        _ = cbHandle
        return (NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type)?.init()
    }()
    private typealias GetKbBrtFn = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias SetKbBrtFn = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool

    private typealias LockScreenFn = @convention(c) () -> Void

    static func lockScreenNow() {
        guard let h = loginHandle, let sym = dlsym(h, "SACLockScreenImmediate") else { return }
        unsafeBitCast(sym, to: LockScreenFn.self)()
    }

    static func getCoreAudioOutputVolume() -> Float {
        var devID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &devID) == noErr else { return 0.5 }
        var vol: Float32 = 0.5
        var volSize = UInt32(MemoryLayout<Float32>.size)
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectGetPropertyData(devID, &volAddr, 0, nil, &volSize, &vol)
        return vol
    }

    static func setCoreAudioOutputVolume(_ value: Float) {
        var devID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &devID) == noErr else { return }
        var vol: Float32 = max(0.0, min(1.0, value))
        var mute: UInt32 = (vol <= 0.005) ? 1 : 0
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectSetPropertyData(devID, &volAddr, 0, nil, UInt32(MemoryLayout<Float32>.size), &vol)
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectSetPropertyData(devID, &muteAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &mute)
    }

    static func getMainDisplayBrightness() -> Float {
        guard let h = dsHandle, let gSym = dlsym(h, "DisplayServicesGetBrightness") else { return 0.5 }
        let getFn = unsafeBitCast(gSym, to: DSGetBrtFn.self)
        var cur: Float = 0.5
        _ = getFn(CGMainDisplayID(), &cur)
        return cur
    }

    static func setMainDisplayBrightness(_ value: Float) {
        guard let h = dsHandle, let sSym = dlsym(h, "DisplayServicesSetBrightness") else { return }
        let setFn = unsafeBitCast(sSym, to: DSSetBrtFn.self)
        _ = setFn(CGMainDisplayID(), max(0.02, min(1.0, value)))
    }

    static func getKeyboardBrightness() -> Float {
        guard let client = kbClient, let cls = object_getClass(client) else { return 0.5 }
        let sel = Selector(("brightnessForKeyboard:"))
        guard let imp = class_getMethodImplementation(cls, sel) else { return 0.5 }
        let v = unsafeBitCast(imp, to: GetKbBrtFn.self)(client, sel, 1)
        return max(0.0, min(1.0, v))
    }

    static func setKeyboardBrightness(_ value: Float) {
        guard let client = kbClient, let cls = object_getClass(client) else { return }
        let sel = Selector(("setBrightness:forKeyboard:"))
        guard let imp = class_getMethodImplementation(cls, sel) else { return }
        _ = unsafeBitCast(imp, to: SetKbBrtFn.self)(client, sel, max(0.0, min(1.0, value)), 1)
    }

    static func setShowsCloseBoxWhenFrontMost(_ show: Bool) {
        guard let h = dfrHandle, let sym = dlsym(h, "DFRSystemModalShowsCloseBoxWhenFrontMost") else { return }
        unsafeBitCast(sym, to: ShowCloseBoxFn.self)(show)
    }

    static func setControlStripPresence(identifier: String, present: Bool) {
        guard let h = dfrHandle, let sym = dlsym(h, "DFRElementSetControlStripPresenceForIdentifier") else { return }
        unsafeBitCast(sym, to: ControlStripPresenceFn.self)(identifier as CFString, present)
    }

    static func addSystemTrayItem(_ item: NSTouchBarItem) {
        let sel = Selector(("addSystemTrayItem:"))
        guard class_getClassMethod(NSTouchBarItem.self, sel) != nil,
              let imp = class_getMethodImplementation(object_getClass(NSTouchBarItem.self), sel) else { return }
        unsafeBitCast(imp, to: AddTrayMsgSend.self)(NSTouchBarItem.self, sel, item)
    }

    static func present(_ touchBar: NSTouchBar, placement: Int64, identifier: String) {
        let sel = Selector(("presentSystemModalTouchBar:placement:systemTrayItemIdentifier:"))
        guard class_getClassMethod(NSTouchBar.self, sel) != nil,
              let imp = class_getMethodImplementation(object_getClass(NSTouchBar.self), sel) else { return }
        unsafeBitCast(imp, to: PresentPlacementMsgSend.self)(NSTouchBar.self, sel, touchBar, placement, identifier as NSString)
    }

    static func dismiss(_ touchBar: NSTouchBar) {
        let sel = Selector(("dismissSystemModalTouchBar:"))
        guard class_getClassMethod(NSTouchBar.self, sel) != nil,
              let imp = class_getMethodImplementation(object_getClass(NSTouchBar.self), sel) else { return }
        unsafeBitCast(imp, to: DismissMsgSend.self)(NSTouchBar.self, sel, touchBar)
    }
}

// MARK: - Models

extension NSColor {
    func oledDimmed(by factor: Double) -> NSColor {
        let f = CGFloat(max(0.15, min(1.0, factor)))
        guard f < 0.995 else { return self }
        let c = self.usingColorSpace(.sRGB) ?? self
        return NSColor(srgbRed: c.redComponent * f, green: c.greenComponent * f, blue: c.blueComponent * f, alpha: c.alphaComponent)
    }
}

struct RGBAColor: Codable, Equatable, Hashable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double = 1.0

    var nsColor: NSColor {
        NSColor(srgbRed: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: CGFloat(a))
    }

    var swiftColor: Color {
        Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    var prefersDarkText: Bool {
        (0.299 * r + 0.587 * g + 0.114 * b) > 0.56
    }

    static func fromSwiftColor(_ color: Color) -> RGBAColor {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? NSColor.systemCyan
        return RGBAColor(r: Double(ns.redComponent), g: Double(ns.greenComponent), b: Double(ns.blueComponent), a: Double(ns.alphaComponent))
    }

    static let presets: [(String, RGBAColor)] = [
        ("Azul Cielo", RGBAColor(r: 0.39, g: 0.76, b: 1.0)),
        ("Menta", RGBAColor(r: 0.49, g: 0.91, b: 0.67)),
        ("Coral", RGBAColor(r: 1.0, g: 0.54, b: 0.50)),
        ("Ámbar", RGBAColor(r: 1.0, g: 0.81, b: 0.44)),
        ("Lavanda", RGBAColor(r: 0.69, g: 0.66, b: 1.0)),
        ("Blanco", RGBAColor(r: 0.96, g: 0.96, b: 0.98)),
        ("Gris Claro", RGBAColor(r: 0.84, g: 0.85, b: 0.88)),
        ("Grafito", RGBAColor(r: 0.22, g: 0.22, b: 0.24)),
        ("Azul", RGBAColor(r: 0.0, g: 0.48, b: 1.0)),
        ("Verde", RGBAColor(r: 0.20, g: 0.78, b: 0.35)),
        ("Naranja", RGBAColor(r: 1.0, g: 0.58, b: 0.15)),
        ("Púrpura", RGBAColor(r: 0.69, g: 0.32, b: 0.87))
    ]
}

enum ShortcutKind: String, Codable, CaseIterable, Identifiable {
    case app = "app"
    case fileOrFolder = "file"
    case webURL = "url"
    case hotkey = "hotkey"
    case windowAction = "window"
    case macShortcut = "macshortcut"
    case customScript = "script"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .app: return "Aplicación"
        case .fileOrFolder: return "Carpeta / Archivo"
        case .webURL: return "Página Web (URL)"
        case .hotkey: return "Atajo de Teclado"
        case .windowAction: return "Gestión de Ventana"
        case .macShortcut: return "Atajo de macOS"
        case .customScript: return "Script (zsh)"
        }
    }
}

enum WindowSnapAction: String, Codable, CaseIterable, Identifiable {
    case leftHalf = "left"
    case rightHalf = "right"
    case maximize = "max"
    case center = "center"
    case fullScreen = "fullscreen"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .leftHalf: return "Mitad Izquierda"
        case .rightHalf: return "Mitad Derecha"
        case .maximize: return "Maximizar (Toda la pantalla)"
        case .center: return "Centrar (78%)"
        case .fullScreen: return "Pantalla completa (macOS)"
        }
    }
    var sfSymbol: String {
        switch self {
        case .leftHalf: return "rectangle.lefthalf.filled"
        case .rightHalf: return "rectangle.righthalf.filled"
        case .maximize: return "rectangle.fill"
        case .center: return "rectangle.center.inset.filled"
        case .fullScreen: return "arrow.up.left.and.arrow.down.right"
        }
    }
}

enum TouchBarSurfaceTheme: String, Codable, CaseIterable, Identifiable {
    case light = "Modo Claro"
    case oled = "Negro OLED"
    case frosted = "Gris Suave"

    var id: String { rawValue }
    var stripNSColor: NSColor {
        switch self {
        case .light: return NSColor(srgbRed: 0.91, green: 0.92, blue: 0.94, alpha: 1.0)
        case .oled: return NSColor.black
        case .frosted: return NSColor(srgbRed: 0.18, green: 0.19, blue: 0.21, alpha: 1.0)
        }
    }
    var stripSwiftColor: Color { Color(nsColor: stripNSColor) }
    var isLight: Bool { self == .light }
}

enum AppAppearanceMode: String, Codable, CaseIterable, Identifiable {
    case light = "Claro"
    case dark = "Oscuro"
    case system = "Sistema"
    var id: String { rawValue }
}

struct StudioButtonItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var color: RGBAColor
    var sfSymbol: String = "sparkles"
    var customIconBase64: String? = nil
    var iconOnly: Bool = false
    var width: Double = 96
    var enabled: Bool = true

    var kind: ShortcutKind = .customScript
    var targetValue: String = ""
    var script: String = "#!/bin/zsh\n"
    var hotkeyKey: String = "c"
    var hotkeyCmd: Bool = true
    var hotkeyShift: Bool = false
    var hotkeyOpt: Bool = false
    var hotkeyCtrl: Bool = false

    var customIconData: Data? {
        get { customIconBase64.flatMap { Data(base64Encoded: $0) } }
        set { customIconBase64 = newValue?.base64EncodedString() }
    }

    mutating func rebuildScriptFromShortcut() {
        switch kind {
        case .app:
            let escaped = targetValue.replacingOccurrences(of: "\"", with: "\\\"")
            script = (targetValue.hasSuffix(".app") && targetValue.hasPrefix("/"))
                ? "#!/bin/zsh\nopen \"\(escaped)\"\n"
                : "#!/bin/zsh\nopen -a \"\(escaped)\"\n"
        case .fileOrFolder:
            let escaped = targetValue.replacingOccurrences(of: "\"", with: "\\\"")
            script = "#!/bin/zsh\nopen \"\(escaped)\"\n"
        case .webURL:
            var u = targetValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !u.isEmpty && !u.contains("://") { u = "https://" + u }
            let escaped = u.replacingOccurrences(of: "\"", with: "\\\"")
            script = "#!/bin/zsh\nopen \"\(escaped)\"\n"
        case .hotkey:
            var mods: [String] = []
            if hotkeyCmd { mods.append("command down") }
            if hotkeyShift { mods.append("shift down") }
            if hotkeyOpt { mods.append("option down") }
            if hotkeyCtrl { mods.append("control down") }
            let modClause = mods.isEmpty ? "" : " using {\(mods.joined(separator: ", "))}"
            let cleanKey = hotkeyKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let keyStmt: String
            switch cleanKey {
            case "space", "espacio": keyStmt = "key code 49\(modClause)"
            case "enter", "return": keyStmt = "key code 36\(modClause)"
            case "tab": keyStmt = "key code 48\(modClause)"
            case "esc", "escape": keyStmt = "key code 53\(modClause)"
            case "delete", "backspace": keyStmt = "key code 51\(modClause)"
            case "left", "izquierda": keyStmt = "key code 123\(modClause)"
            case "right", "derecha": keyStmt = "key code 124\(modClause)"
            case "down", "abajo": keyStmt = "key code 125\(modClause)"
            case "up", "arriba": keyStmt = "key code 126\(modClause)"
            default:
                let ch = cleanKey.isEmpty ? "c" : String(cleanKey.prefix(1))
                let safeCh = ch.replacingOccurrences(of: "\"", with: "\\\"")
                keyStmt = "keystroke \"\(safeCh)\"\(modClause)"
            }
            script = "#!/bin/zsh\nosascript -e 'tell application \"System Events\" to \(keyStmt)'\n"
        case .windowAction:
            let snap = WindowSnapAction(rawValue: targetValue) ?? .leftHalf
            script = Self.windowSnapScript(for: snap)
        case .macShortcut:
            let escaped = targetValue.replacingOccurrences(of: "\"", with: "\\\"")
            script = "#!/bin/zsh\nshortcuts run \"\(escaped)\"\n"
        case .customScript:
            break
        }
    }

    static func windowSnapScript(for snap: WindowSnapAction) -> String {
        let mode = snap.rawValue
        return """
#!/bin/zsh
osascript <<'EOF'
tell application "Finder"
    set desktopBounds to bounds of window of desktop
end tell
set screenW to item 3 of desktopBounds
set screenH to item 4 of desktopBounds
set menuH to 28
set usableH to screenH - menuH
tell application "System Events"
    set frontApp to first application process whose frontmost is true
    tell frontApp
        if (count of windows) > 0 then
            set win to front window
            if "\(mode)" is "left" then
                set position of win to {0, menuH}
                set size of win to {screenW / 2, usableH}
            else if "\(mode)" is "right" then
                set position of win to {screenW / 2, menuH}
                set size of win to {screenW / 2, usableH}
            else if "\(mode)" is "max" then
                set position of win to {0, menuH}
                set size of win to {screenW, usableH}
            else
                set w to screenW * 0.76
                set h to usableH * 0.80
                set position of win to {(screenW - w) / 2, menuH + (usableH - h) / 2}
                set size of win to {w, h}
            end if
        end if
    end tell
end tell
EOF
"""
    }
}

struct TouchBarProfile: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var sfSymbol: String = "square.stack.3d.up"
    var buttons: [StudioButtonItem]
    var customIconBase64: String? = nil
    var useCustomColor: Bool? = nil
    var color: RGBAColor? = nil
    var iconOnly: Bool? = nil
    var width: Double? = nil

    var effectiveUseCustomColor: Bool { useCustomColor ?? false }
    var effectiveColor: RGBAColor { color ?? RGBAColor(r: 0.39, g: 0.76, b: 1.0) }
    var effectiveIconOnly: Bool { iconOnly ?? false }
    var effectiveWidth: Double { width ?? 86 }

    var customIconData: Data? {
        get { customIconBase64.flatMap { Data(base64Encoded: $0) } }
        set { customIconBase64 = newValue?.base64EncodedString() }
    }

    func resolvedPillColor(barTheme: TouchBarSurfaceTheme) -> RGBAColor {
        if effectiveUseCustomColor { return effectiveColor }
        return barTheme.isLight ? RGBAColor(r: 0.85, g: 0.89, b: 0.98) : RGBAColor(r: 0.24, g: 0.28, b: 0.38)
    }

    func buttonModel(barTheme: TouchBarSurfaceTheme) -> StudioButtonItem {
        StudioButtonItem(
            title: name,
            color: resolvedPillColor(barTheme: barTheme),
            sfSymbol: sfSymbol,
            customIconBase64: customIconBase64,
            iconOnly: effectiveIconOnly,
            width: effectiveWidth
        )
    }
}

enum RightWidgetKind: String, Codable, CaseIterable, Identifiable {
    case media = "media"
    case cpu = "cpu"
    case pomodoro = "pomodoro"
    case caffeine = "caffeine"
    case stopwatch = "stopwatch"
    case clipboard = "clipboard"
    case todo = "todo"
    case weather = "weather"
    case mic = "mic"
    case volume = "volume"
    case brightness = "brightness"
    case battery = "battery"
    case clock = "clock"
    case autocorrect = "autocorrect"
    case screenshot = "screenshot"
    case lock = "lock"
    case pinnedApp = "pinnedApp"
    case pinnedScript = "pinnedScript"
    case close = "close"

    var id: String { rawValue }

    var defaultLabel: String {
        switch self {
        case .media: return "Música"
        case .cpu: return "Monitor CPU"
        case .pomodoro: return "Pomodoro"
        case .caffeine: return "Cafeína"
        case .stopwatch: return "Cronómetro"
        case .clipboard: return "Portapapeles"
        case .todo: return "Mini Tareas"
        case .weather: return "Clima"
        case .mic: return "Micrófono"
        case .volume: return "Volumen"
        case .brightness: return "Brillo"
        case .battery: return "Batería"
        case .clock: return "Reloj"
        case .autocorrect: return "Corregir"
        case .screenshot: return "Captura"
        case .lock: return "Bloquear"
        case .pinnedApp: return "App fija"
        case .pinnedScript: return "Script fijo"
        case .close: return "Ocultar (✕)"
        }
    }

    var defaultSymbol: String {
        switch self {
        case .media: return "music.note"
        case .cpu: return "cpu"
        case .pomodoro: return "timer"
        case .caffeine: return "cup.and.saucer.fill"
        case .stopwatch: return "stopwatch"
        case .clipboard: return "doc.on.clipboard"
        case .todo: return "checklist"
        case .weather: return "cloud.sun.fill"
        case .mic: return "mic.fill"
        case .volume: return "speaker.wave.2"
        case .brightness: return "sun.max"
        case .battery: return "battery.75percent"
        case .clock: return "clock"
        case .autocorrect: return "textformat.abc.dottedunderline"
        case .screenshot: return "camera.fill"
        case .lock: return "lock.fill"
        case .pinnedApp: return "app.badge"
        case .pinnedScript: return "terminal.fill"
        case .close: return "xmark"
        }
    }

    var defaultWidth: Double {
        switch self {
        case .media: return 114
        case .cpu: return 66
        case .pomodoro: return 72
        case .caffeine: return 40
        case .stopwatch: return 72
        case .clipboard: return 40
        case .todo: return 116
        case .weather: return 64
        case .mic: return 38
        case .volume: return 38
        case .brightness: return 38
        case .battery: return 64
        case .clock: return 64
        case .autocorrect: return 80
        case .screenshot: return 38
        case .lock: return 38
        case .pinnedApp: return 42
        case .pinnedScript: return 82
        case .close: return 34
        }
    }

    var defaultIconOnly: Bool {
        switch self {
        case .caffeine, .clipboard, .mic, .volume, .brightness, .screenshot, .lock, .pinnedApp, .close: return true
        default: return false
        }
    }

    var supportsCompactToggle: Bool {
        switch self {
        case .media, .todo, .weather, .battery, .clock, .autocorrect, .screenshot, .lock, .pinnedApp, .pinnedScript: return true
        default: return false
        }
    }

    var compactToggleLabel: String {
        switch self {
        case .clock: return "Solo hora (sin ícono)"
        case .battery: return "Solo ícono de batería"
        case .media: return "Solo ícono Play/Pausa"
        case .todo: return "Solo ícono de tareas"
        case .weather: return "Solo temperatura"
        default: return "Solo ícono"
        }
    }

    var supportsCustomTitle: Bool {
        switch self {
        case .autocorrect, .screenshot, .lock, .pinnedApp, .pinnedScript: return true
        default: return false
        }
    }
}

struct RightWidgetItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var kind: RightWidgetKind
    var enabled: Bool = true
    var width: Double
    var useCustomColor: Bool = false
    var customColor: RGBAColor = RGBAColor(r: 0.39, g: 0.76, b: 1.0)
    var iconOnly: Bool = false
    var customTitle: String = ""
    var customSFSymbol: String = ""
    var customIconBase64: String? = nil
    var targetValue: String = ""
    var script: String = ""

    var customIconData: Data? {
        get { customIconBase64.flatMap { Data(base64Encoded: $0) } }
        set { customIconBase64 = newValue?.base64EncodedString() }
    }

    var displayTitle: String {
        let t = customTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { return t }
        if kind == .pinnedApp && !targetValue.isEmpty { return targetValue }
        return kind.defaultLabel
    }

    var effectiveSymbol: String {
        let s = customSFSymbol.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? kind.defaultSymbol : s
    }

    static func makeDefault(_ kind: RightWidgetKind, enabled: Bool = true) -> RightWidgetItem {
        RightWidgetItem(
            kind: kind,
            enabled: enabled,
            width: kind.defaultWidth,
            useCustomColor: kind == .autocorrect,
            customColor: kind == .autocorrect ? RGBAColor(r: 0.69, g: 0.66, b: 1.0) : RGBAColor(r: 0.39, g: 0.76, b: 1.0),
            iconOnly: kind.defaultIconOnly
        )
    }
}

enum IdleAnimationStyle: String, Codable, CaseIterable, Identifiable {
    case aurora = "Aurora Fluida"
    case waves = "Olas de Neón"
    case stars = "Partículas"
    case pulse = "Ecualizador"
    case zenClock = "Reloj Zen"

    var id: String { rawValue }

    var sfSymbol: String {
        switch self {
        case .aurora: return "sparkles"
        case .waves: return "water.waves"
        case .stars: return "moon.stars.fill"
        case .pulse: return "waveform.path.ecg"
        case .zenClock: return "clock.fill"
        }
    }
}

enum IdleColorPalette: String, Codable, CaseIterable, Identifiable {
    case pastel = "Pastel Claro"
    case ocean = "Océano"
    case sunset = "Atardecer"
    case neon = "Neón OLED"
    case minimal = "Minimalista"

    var id: String { rawValue }

    var isLightBackground: Bool { self == .pastel }

    var backgroundNSColor: NSColor {
        switch self {
        case .pastel: return NSColor(srgbRed: 0.93, green: 0.94, blue: 0.98, alpha: 1.0)
        case .ocean: return NSColor(srgbRed: 0.03, green: 0.07, blue: 0.16, alpha: 1.0)
        case .sunset: return NSColor(srgbRed: 0.10, green: 0.04, blue: 0.09, alpha: 1.0)
        case .neon: return NSColor.black
        case .minimal: return NSColor(srgbRed: 0.04, green: 0.04, blue: 0.05, alpha: 1.0)
        }
    }

    var colors: [NSColor] {
        switch self {
        case .pastel:
            return [
                NSColor(srgbRed: 0.36, green: 0.74, blue: 1.0, alpha: 1.0),
                NSColor(srgbRed: 0.68, green: 0.62, blue: 1.0, alpha: 1.0),
                NSColor(srgbRed: 0.42, green: 0.88, blue: 0.68, alpha: 1.0),
                NSColor(srgbRed: 1.0, green: 0.62, blue: 0.60, alpha: 1.0)
            ]
        case .ocean:
            return [
                NSColor(srgbRed: 0.05, green: 0.68, blue: 1.0, alpha: 1.0),
                NSColor(srgbRed: 0.18, green: 0.92, blue: 0.84, alpha: 1.0),
                NSColor(srgbRed: 0.25, green: 0.42, blue: 1.0, alpha: 1.0),
                NSColor(srgbRed: 0.48, green: 0.84, blue: 1.0, alpha: 1.0)
            ]
        case .sunset:
            return [
                NSColor(srgbRed: 1.0, green: 0.38, blue: 0.42, alpha: 1.0),
                NSColor(srgbRed: 1.0, green: 0.72, blue: 0.26, alpha: 1.0),
                NSColor(srgbRed: 0.94, green: 0.32, blue: 0.68, alpha: 1.0),
                NSColor(srgbRed: 0.64, green: 0.34, blue: 0.96, alpha: 1.0)
            ]
        case .neon:
            return [
                NSColor(srgbRed: 0.0, green: 0.95, blue: 1.0, alpha: 1.0),
                NSColor(srgbRed: 0.85, green: 0.20, blue: 1.0, alpha: 1.0),
                NSColor(srgbRed: 0.20, green: 1.0, blue: 0.56, alpha: 1.0),
                NSColor(srgbRed: 1.0, green: 0.22, blue: 0.62, alpha: 1.0)
            ]
        case .minimal:
            return [
                NSColor(white: 0.92, alpha: 1.0),
                NSColor(white: 0.65, alpha: 1.0),
                NSColor(srgbRed: 0.58, green: 0.76, blue: 1.0, alpha: 1.0),
                NSColor(white: 0.82, alpha: 1.0)
            ]
        }
    }
}

struct IdleAnimationConfig: Codable, Equatable {
    var enabled: Bool = true
    var timeoutSeconds: Int = 45
    var style: IdleAnimationStyle = .aurora
    var palette: IdleColorPalette = .ocean
    var showClockOverlay: Bool = true
    var speed: Double = 1.0
}

struct TodoItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var done: Bool = false
}

struct ClipboardEntry: Identifiable, Equatable {
    var id: UUID = UUID()
    var text: String
    var date: Date = Date()
}

struct MiniAppsConfig: Codable, Equatable {
    var pomoWorkMinutes: Int = 25
    var pomoBreakMinutes: Int = 5
    var pomoSoundName: String = "Glass"
    var pomoAutoBreak: Bool = true
    var pomoCompletedToday: Int = 0
    var pomoLastDate: String = ""
    var caffeineDurationMinutes: Int = 0
    var clipboardHistoryEnabled: Bool = true
    var weatherCity: String = ""
    var weatherUseFahrenheit: Bool = false
    var todos: [TodoItem] = []

    static let soundChoices: [String] = ["Glass", "Hero", "Ping", "Submarine", "Funk", "Pop", "Purr", "Sin sonido"]
}

enum ClockFormatOption: String, Codable, CaseIterable, Identifiable {
    case h24 = "24h (19:30)"
    case h24Sec = "24h + seg (19:30:45)"
    case h12 = "12h AM/PM (7:30 PM)"
    case h12Compact = "12h compacto (7:30)"
    case day24 = "Día + 24h (Jue 19:30)"
    case day12 = "Día + 12h (Jue 7:30 PM)"

    var id: String { rawValue }

    var recommendedWidth: Double {
        switch self {
        case .h24: return 64
        case .h24Sec: return 84
        case .h12: return 84
        case .h12Compact: return 60
        case .day24: return 94
        case .day12: return 114
        }
    }

    func formatted(date: Date = Date()) -> String {
        let timeFmt = DateFormatter()
        timeFmt.locale = Locale(identifier: "en_US_POSIX")
        switch self {
        case .h24:
            timeFmt.dateFormat = "HH:mm"
            return timeFmt.string(from: date)
        case .h24Sec:
            timeFmt.dateFormat = "HH:mm:ss"
            return timeFmt.string(from: date)
        case .h12:
            timeFmt.dateFormat = "h:mm a"
            return timeFmt.string(from: date)
        case .h12Compact:
            timeFmt.dateFormat = "h:mm"
            return timeFmt.string(from: date)
        case .day24:
            let dayFmt = DateFormatter(); dayFmt.locale = Locale(identifier: "es_ES"); dayFmt.dateFormat = "EEE"
            let d = dayFmt.string(from: date).replacingOccurrences(of: ".", with: "").capitalized
            timeFmt.dateFormat = "HH:mm"
            return "\(d) \(timeFmt.string(from: date))"
        case .day12:
            let dayFmt = DateFormatter(); dayFmt.locale = Locale(identifier: "es_ES"); dayFmt.dateFormat = "EEE"
            let d = dayFmt.string(from: date).replacingOccurrences(of: ".", with: "").capitalized
            timeFmt.dateFormat = "h:mm a"
            return "\(d) \(timeFmt.string(from: date))"
        }
    }
}

struct StudioConfigV3: Codable {
    var profiles: [TouchBarProfile]
    var activeProfileIndex: Int = 0
    var barTheme: TouchBarSurfaceTheme = .light
    var keepControlStripOnRight: Bool = false
    var showProfileSwitcher: Bool = true
    var showLiveMic: Bool = true
    var showLivePomodoro: Bool = false
    var showLiveCPU: Bool = false
    var showLiveMedia: Bool = false
    var showSliders: Bool = true
    var showLiveBattery: Bool = true
    var showLiveClock: Bool = true
    var liveBarEnabled: Bool = true
    var appAppearance: AppAppearanceMode = .light
    var rightWidgets: [RightWidgetItem]? = nil
    var idleConfig: IdleAnimationConfig? = nil
    var touchBarBrightness: Double? = nil
    var miniApps: MiniAppsConfig? = nil
    var clockFormat: ClockFormatOption? = nil
}

// Legacy v2 config for automatic lossless migration
struct LegacyStudioConfigV2: Codable {
    var buttons: [StudioButtonItem]
    var barTheme: TouchBarSurfaceTheme?
    var keepControlStripOnRight: Bool?
    var showLiveClock: Bool?
    var showLiveBattery: Bool?
    var liveBarEnabled: Bool?
    var appAppearance: AppAppearanceMode?
}

// MARK: - Icon Helper

enum IconHelper {
    static let sfChoices: [(String, String)] = [
        ("gearshape", "Sistema"),
        ("cpu", "CPU"),
        ("mic.fill", "Micrófono"),
        ("folder.fill", "Carpeta"),
        ("terminal.fill", "Terminal"),
        ("circle.lefthalf.filled", "Tema"),
        ("sparkles", "IA"),
        ("globe", "Web"),
        ("keyboard", "Atajo"),
        ("bolt.fill", "Acción"),
        ("timer", "Pomodoro"),
        ("play.fill", "Play"),
        ("camera.fill", "Captura"),
        ("lock.fill", "Bloquear"),
        ("rectangle.lefthalf.filled", "Ventana Izq"),
        ("rectangle.righthalf.filled", "Ventana Der"),
        ("textformat.abc.dottedunderline", "Ortografía")
    ]

    static func pngData(from image: NSImage, pixels: Int = 64) -> Data? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = NSSize(width: pixels, height: pixels)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels), from: .zero, operation: .copy, fraction: 1.0)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    static func resizedImage(from data: Data, size: CGFloat, brightness: Double = 1.0) -> NSImage? {
        guard let src = NSImage(data: data) else { return nil }
        let target = NSImage(size: NSSize(width: size, height: size))
        target.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        let rect = NSRect(x: 0, y: 0, width: size, height: size)
        NSBezierPath(roundedRect: rect, xRadius: size * 0.22, yRadius: size * 0.22).addClip()
        src.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0)
        let f = max(0.15, min(1.0, brightness))
        if f < 0.995 {
            NSColor.black.withAlphaComponent(CGFloat(1.0 - f)).setFill()
            rect.fill(using: .sourceAtop)
        }
        target.unlockFocus()
        target.isTemplate = false
        return target
    }

    static func appIconPNG(appNameOrPath: String) -> Data? {
        let candidates = appNameOrPath.hasPrefix("/") ? [appNameOrPath] : [
            "/Applications/\(appNameOrPath).app",
            "/System/Applications/\(appNameOrPath).app",
            "/System/Applications/Utilities/\(appNameOrPath).app",
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/\(appNameOrPath).app").path
        ]
        guard let path = candidates.first(where: { FileManager.default.fileExists(atPath: $0) }) else { return nil }
        return pngData(from: NSWorkspace.shared.icon(forFile: path), pixels: 64)
    }
}

// MARK: - 1-Tap Universal Autocorrect Helper (Spanish + English Preservation)

@MainActor
enum AutocorrectHelper {
    private static var isBusy = false

    static func runOnFocusedField(onStatus: @escaping (String) -> Void) {
        guard !isBusy else { return }
        isBusy = true

        let pb = NSPasteboard.general
        let savedString = pb.string(forType: .string)
        let savedRTF = pb.data(forType: .rtf)
        let savedHTML = pb.data(forType: .html)
        let initialCount = pb.changeCount

        let restoreClipboard = {
            pb.clearContents()
            var wroteAny = false
            if let s = savedString { pb.setString(s, forType: .string); wroteAny = true }
            if let rtf = savedRTF { pb.setData(rtf, forType: .rtf); wroteAny = true }
            if let html = savedHTML { pb.setData(html, forType: .html); wroteAny = true }
            if !wroteAny { pb.clearContents() }
        }

        // Step 1: Try copying current selection with ⌘C
        postCmdKey(8) // kVK_ANSI_C

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
            if pb.changeCount != initialCount {
                processCopiedText(pb: pb, restoreClipboard: restoreClipboard, onStatus: onStatus)
            } else {
                // Nothing selected -> select all in focused field (⌘A) then copy (⌘C)
                postCmdKey(0) // kVK_ANSI_A
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                    let beforeSecondCopy = pb.changeCount
                    postCmdKey(8) // kVK_ANSI_C
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
                        if pb.changeCount == beforeSecondCopy {
                            isBusy = false
                            onStatus("No se detectó texto en el campo activo")
                            return
                        }
                        processCopiedText(pb: pb, restoreClipboard: restoreClipboard, onStatus: onStatus)
                    }
                }
            }
        }
    }

    private static func processCopiedText(
        pb: NSPasteboard,
        restoreClipboard: @escaping () -> Void,
        onStatus: @escaping (String) -> Void
    ) {
        guard let original = pb.string(forType: .string), !original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            restoreClipboard()
            isBusy = false
            onStatus("No se detectó texto para corregir")
            return
        }

        guard original.count <= 15000 else {
            restoreClipboard()
            isBusy = false
            onStatus("Texto demasiado largo para corrección instantánea")
            return
        }

        let (corrected, fixCount) = autocorrectSpanish(original)
        if fixCount == 0 || corrected == original {
            restoreClipboard()
            isBusy = false
            onStatus("Texto sin errores detectados")
            return
        }

        pb.clearContents()
        pb.setString(corrected, forType: .string)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            postCmdKey(9) // kVK_ANSI_V
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                restoreClipboard()
                isBusy = false
                onStatus("Corregidas \(fixCount) palabra\(fixCount == 1 ? "" : "s")")
            }
        }
    }

    private static func postCmdKey(_ virtualKey: CGKeyCode) {
        guard let src = CGEventSource(stateID: .combinedSessionState),
              let down = CGEvent(keyboardEventSource: src, virtualKey: virtualKey, keyDown: true),
              let up = CGEvent(keyboardEventSource: src, virtualKey: virtualKey, keyDown: false) else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    static func autocorrectSpanish(_ text: String) -> (String, Int) {
        let checker = NSSpellChecker.shared
        let ns = text as NSString
        let mutable = NSMutableString(string: text)
        var offset = 0
        var replacements: [(NSRange, String)] = []
        let skipChars = CharacterSet.decimalDigits.union(CharacterSet(charactersIn: "/\\_@#:=.~$"))
        let boundarySkip: Set<Character> = ["/", "\\", "_", "@", "#", ":", "~"]

        while offset < ns.length {
            let range = checker.checkSpelling(
                of: text,
                startingAt: offset,
                language: "es",
                wrap: false,
                inSpellDocumentWithTag: 0,
                wordCount: nil
            )
            if range.location == NSNotFound || range.location < offset { break }
            offset = range.location + range.length
            let word = ns.substring(with: range)

            // Skip single characters, numbers, symbols, ALL-CAPS acronyms, and camelCase/PascalCase tech terms
            if word.count <= 1 { continue }
            if word.rangeOfCharacter(from: skipChars) != nil { continue }
            if word == word.uppercased() && word != word.lowercased() { continue }
            if word.dropFirst().contains(where: { $0.isUppercase }) { continue }

            // Skip tokens embedded in URLs, file paths, handles, emails, or dotted identifiers (e.g. foo.bar)
            if range.location > 0 {
                let prevStr = ns.substring(with: NSRange(location: range.location - 1, length: 1))
                if let ch = prevStr.first, boundarySkip.contains(ch) { continue }
                if chIsDotConnected(ns, dotIndex: range.location - 1, before: true) { continue }
            }
            if range.location + range.length < ns.length {
                let nextStr = ns.substring(with: NSRange(location: range.location + range.length, length: 1))
                if let ch = nextStr.first, boundarySkip.contains(ch) { continue }
                if chIsDotConnected(ns, dotIndex: range.location + range.length, before: false) { continue }
            }

            // Preserve valid English words (e.g. Claude, build, commit, file, etc.)
            let enCheck = checker.checkSpelling(
                of: word,
                startingAt: 0,
                language: "en",
                wrap: false,
                inSpellDocumentWithTag: 0,
                wordCount: nil
            )
            if enCheck.location == NSNotFound { continue }

            // Preserve capitalized proper nouns mid-sentence
            let isCapitalized = word.first?.isUppercase == true
            let isSentenceStart: Bool = {
                if range.location == 0 { return true }
                let prefix = ns.substring(to: range.location).trimmingCharacters(in: .whitespaces)
                guard let last = prefix.last else { return true }
                return ".!?\n¡¿".contains(last)
            }()
            if isCapitalized && !isSentenceStart { continue }

            if let corr = checker.correction(forWordRange: range, in: text, language: "es", inSpellDocumentWithTag: 0),
               corr != word {
                replacements.append((range, corr))
            } else if let guess = checker.guesses(forWordRange: range, in: text, language: "es", inSpellDocumentWithTag: 0)?.first,
                      guess != word {
                replacements.append((range, guess))
            }
        }

        for (r, rep) in replacements.reversed() {
            mutable.replaceCharacters(in: r, with: rep)
        }
        return (mutable as String, replacements.count)
    }

    private static func chIsDotConnected(_ ns: NSString, dotIndex: Int, before: Bool) -> Bool {
        guard dotIndex >= 0 && dotIndex < ns.length else { return false }
        let ch = ns.substring(with: NSRange(location: dotIndex, length: 1))
        guard ch == "." else { return false }
        let neighbor = before ? dotIndex - 1 : dotIndex + 1
        guard neighbor >= 0 && neighbor < ns.length else { return false }
        let nStr = ns.substring(with: NSRange(location: neighbor, length: 1))
        return nStr.rangeOfCharacter(from: .alphanumerics) != nil
    }
}

// MARK: - Native AXUIElement Window Manager & CGEvent Hotkey Helper (Zero AppleScript!)

@MainActor
enum WindowSnapHelper {
    static func snapFrontmostWindow(_ action: WindowSnapAction) -> String {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            return "No hay una aplicación activa"
        }
        let appEl = AXUIElementCreateApplication(app.processIdentifier)
        guard let win = resolveTargetWindow(for: appEl) else {
            return "No se encontró una ventana activa en \(app.localizedName ?? "la app")"
        }
        let appName = app.localizedName ?? "la app"

        // Native macOS Full Screen toggle (green button / AXFullScreen)
        if action == .fullScreen {
            var fsRef: CFTypeRef?
            let curFS = (AXUIElementCopyAttributeValue(win, "AXFullScreen" as CFString, &fsRef) == .success) && ((fsRef as? Bool) == true)
            let nextFS: CFBoolean = curFS ? kCFBooleanFalse : kCFBooleanTrue
            if AXUIElementSetAttributeValue(win, "AXFullScreen" as CFString, nextFS) == .success {
                return curFS ? "Saliendo de pantalla completa (\(appName))" : "Pantalla completa (\(appName))"
            }
            var btnRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(win, "AXFullScreenButton" as CFString, &btnRef) == .success,
               let bRef = btnRef {
                let btnEl = bRef as! AXUIElement
                if AXUIElementPerformAction(btnEl, kAXPressAction as CFString) == .success {
                    return "Pantalla completa alternada (\(appName))"
                }
            }
            _ = postHotkey(key: "f", cmd: true, shift: false, opt: false, ctrl: true)
            return "Pantalla completa alternada (\(appName))"
        }

        // If window is currently in native full-screen, exit full-screen first
        var fsRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(win, "AXFullScreen" as CFString, &fsRef) == .success,
           let isFS = fsRef as? Bool, isFS {
            AXUIElementSetAttributeValue(win, "AXFullScreen" as CFString, kCFBooleanFalse)
            return "Saliendo de pantalla completa en \(appName) — toca de nuevo"
        }

        let primaryH = NSScreen.screens.first?.frame.height ?? 900
        let screen = screenForWindow(win, primaryHeight: primaryH) ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return "Pantalla no disponible" }

        let vis = screen.visibleFrame
        let axX = vis.minX
        let axY = primaryH - vis.maxY
        let axW = vis.width
        let axH = vis.height

        var targetPos = CGPoint(x: axX, y: axY)
        var targetSize = CGSize(width: axW, height: axH)

        switch action {
        case .leftHalf:
            targetPos = CGPoint(x: axX, y: axY)
            targetSize = CGSize(width: floor(axW / 2.0), height: axH)
        case .rightHalf:
            let leftW = floor(axW / 2.0)
            targetPos = CGPoint(x: axX + leftW, y: axY)
            targetSize = CGSize(width: axW - leftW, height: axH)
        case .maximize:
            targetPos = CGPoint(x: axX, y: axY)
            targetSize = CGSize(width: axW, height: axH)
        case .center:
            let w = round(axW * 0.78)
            let h = round(axH * 0.82)
            targetPos = CGPoint(x: round(axX + (axW - w) / 2.0), y: round(axY + (axH - h) / 2.0))
            targetSize = CGSize(width: w, height: h)
        case .fullScreen:
            break
        }

        // Temporarily disable AXEnhancedUserInterface (Electron / Chromium / Chrome smooth snap fix)
        var enhancedRef: CFTypeRef?
        let hadEnhanced: Bool
        if AXUIElementCopyAttributeValue(appEl, "AXEnhancedUserInterface" as CFString, &enhancedRef) == .success,
           let b = enhancedRef as? Bool, b {
            hadEnhanced = true
            AXUIElementSetAttributeValue(appEl, "AXEnhancedUserInterface" as CFString, kCFBooleanFalse)
        } else {
            hadEnhanced = false
        }

        let applyFrame: () -> (AXError, AXError) = {
            var p = targetPos
            var s = targetSize
            var ePos: AXError = .failure
            var eSize: AXError = .failure
            if action == .maximize {
                // Move to top-left origin FIRST so expanding width is never clamped by right screen edge
                if let pv = AXValueCreate(.cgPoint, &p) { ePos = AXUIElementSetAttributeValue(win, kAXPositionAttribute as CFString, pv) }
                if let sv = AXValueCreate(.cgSize, &s) { eSize = AXUIElementSetAttributeValue(win, kAXSizeAttribute as CFString, sv) }
            } else {
                // Shrink/resize first so moving to right half isn't clamped
                if let sv = AXValueCreate(.cgSize, &s) { eSize = AXUIElementSetAttributeValue(win, kAXSizeAttribute as CFString, sv) }
                if let pv = AXValueCreate(.cgPoint, &p) { ePos = AXUIElementSetAttributeValue(win, kAXPositionAttribute as CFString, pv) }
                var s2 = targetSize
                if let sv2 = AXValueCreate(.cgSize, &s2) { eSize = AXUIElementSetAttributeValue(win, kAXSizeAttribute as CFString, sv2) }
            }
            return (ePos, eSize)
        }

        let (errPos, errSize) = applyFrame()

        // Second pass after 55 ms ensures Electron/Chromium windows (Antigravity, Chrome, VS Code) finish expanding
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) {
            _ = applyFrame()
            if hadEnhanced {
                AXUIElementSetAttributeValue(appEl, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
            }
        }

        if errPos == .success || errSize == .success {
            return "Ventana ajustada: \(action.label) (\(appName))"
        }
        return "No se pudo mover la ventana de \(appName)"
    }

    private static func resolveTargetWindow(for appEl: AXUIElement) -> AXUIElement? {
        var ref: CFTypeRef?
        if AXUIElementCopyAttributeValue(appEl, kAXFocusedWindowAttribute as CFString, &ref) == .success,
           let r = ref {
            return (r as! AXUIElement)
        }
        ref = nil
        if AXUIElementCopyAttributeValue(appEl, kAXMainWindowAttribute as CFString, &ref) == .success,
           let r = ref {
            return (r as! AXUIElement)
        }
        ref = nil
        if AXUIElementCopyAttributeValue(appEl, kAXWindowsAttribute as CFString, &ref) == .success,
           let arr = ref as? [AXUIElement], let first = arr.first {
            return first
        }
        return nil
    }

    private static func screenForWindow(_ win: AXUIElement, primaryHeight: CGFloat) -> NSScreen? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(win, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(win, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let pRef = posRef, let sRef = sizeRef else { return nil }
        var pos = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(pRef as! AXValue, .cgPoint, &pos)
        AXValueGetValue(sRef as! AXValue, .cgSize, &size)
        let centerAppKit = NSPoint(x: pos.x + size.width / 2.0, y: primaryHeight - (pos.y + size.height / 2.0))
        return NSScreen.screens.first(where: { $0.frame.contains(centerAppKit) })
    }

    static func postHotkey(key: String, cmd: Bool, shift: Bool, opt: Bool, ctrl: Bool) -> Bool {
        guard let code = keyCode(for: key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()),
              let src = CGEventSource(stateID: .combinedSessionState),
              let down = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: true),
              let up = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: false) else {
            return false
        }
        var flags: CGEventFlags = []
        if cmd { flags.insert(.maskCommand) }
        if shift { flags.insert(.maskShift) }
        if opt { flags.insert(.maskAlternate) }
        if ctrl { flags.insert(.maskControl) }
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }

    private static func keyCode(for key: String) -> CGKeyCode? {
        let map: [String: CGKeyCode] = [
            "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
            "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19,
            "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28,
            "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "l": 37, "j": 38,
            "k": 40, ";": 41, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47,
            "enter": 36, "return": 36, "tab": 48, "space": 49, "espacio": 49,
            "delete": 51, "backspace": 51, "esc": 53, "escape": 53,
            "left": 123, "izquierda": 123, "right": 124, "derecha": 124,
            "down": 125, "abajo": 125, "up": 126, "arriba": 126
        ]
        return map[key]
    }
}

// MARK: - Ultra-Premium Touch Bar Keycap Renderer (Micro-Gradient + Top Specular Rim)

enum TouchBarKeycapRenderer {
    static func drawKeycap(in rect: NSRect, ctx: CGContext, baseColor: NSColor, isPressed: Bool, isFlipped: Bool) {
        let insetRect = rect.insetBy(dx: 0.5, dy: 0.5)
        guard insetRect.width > 4 && insetRect.height > 4 else { return }
        let radius: CGFloat = 6.5
        let path = CGPath(roundedRect: insetRect, cornerWidth: radius, cornerHeight: radius, transform: nil)

        let srgb = baseColor.usingColorSpace(.sRGB) ?? baseColor
        let luma = 0.299 * srgb.redComponent + 0.587 * srgb.greenComponent + 0.114 * srgb.blueComponent
        let isLight = luma > 0.55

        let pressedBase: NSColor = isPressed
            ? (srgb.blended(withFraction: isLight ? 0.14 : 0.22, of: isLight ? .black : .white) ?? srgb)
            : srgb

        let topColor = pressedBase.blended(withFraction: isLight ? 0.08 : 0.12, of: .white) ?? pressedBase
        let bottomColor = pressedBase.blended(withFraction: isLight ? 0.06 : 0.14, of: .black) ?? pressedBase

        let topY = isFlipped ? insetRect.minY : insetRect.maxY
        let botY = isFlipped ? insetRect.maxY : insetRect.minY

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()

        // 1. Subtle vertical micro-gradient for sculpted hardware keycap feel
        if let grad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [topColor.cgColor, pressedBase.cgColor, bottomColor.cgColor] as CFArray,
            locations: [0.0, 0.45, 1.0]
        ) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: insetRect.midX, y: topY),
                end: CGPoint(x: insetRect.midX, y: botY),
                options: []
            )
        } else {
            ctx.setFillColor(pressedBase.cgColor)
            ctx.fill(insetRect)
        }

        // 2. Top edge specular sheen (light catching the beveled upper edge)
        let sheenY = isFlipped ? insetRect.minY : (insetRect.maxY - 1.3)
        let sheenRect = CGRect(x: insetRect.minX, y: sheenY, width: insetRect.width, height: 1.3)
        ctx.setFillColor(NSColor.white.withAlphaComponent(isLight ? 0.52 : 0.22).cgColor)
        ctx.fill(sheenRect)
        ctx.restoreGState()

        // 3. Hairline precision rim stroke
        ctx.saveGState()
        ctx.addPath(path)
        let borderCol = isLight
            ? NSColor.black.withAlphaComponent(0.11)
            : NSColor.white.withAlphaComponent(0.14)
        ctx.setStrokeColor(borderCol.cgColor)
        ctx.setLineWidth(0.75)
        ctx.strokePath()
        ctx.restoreGState()
    }
}

final class PremiumKeycapCell: NSButtonCell {
    var keycapColor: NSColor = NSColor(white: 0.22, alpha: 1.0)

    override func drawBezel(withFrame frame: NSRect, in controlView: NSView) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        TouchBarKeycapRenderer.drawKeycap(in: frame, ctx: ctx, baseColor: keycapColor, isPressed: isHighlighted, isFlipped: controlView.isFlipped)
    }
}

// MARK: - Live Touch Bar Native Button

final class ActionTouchButton: NSButton {
    var onTap: (() -> Void)?
    var widthConstraint: NSLayoutConstraint?

    override var bezelColor: NSColor? {
        didSet {
            if let cell = self.cell as? PremiumKeycapCell, let c = bezelColor {
                cell.keycapColor = c
                needsDisplay = true
            }
        }
    }

    init(item: StudioButtonItem, brightness: Double = 1.0, onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)
        let customCell = PremiumKeycapCell()
        customCell.bezelStyle = .rounded
        customCell.isBordered = true
        self.cell = customCell
        translatesAutoresizingMaskIntoConstraints = false
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        self.target = self
        self.action = #selector(handleClick)

        let wc = widthAnchor.constraint(equalToConstant: CGFloat(max(32, min(200, item.width))))
        widthConstraint = wc
        NSLayoutConstraint.activate([wc, heightAnchor.constraint(equalToConstant: 30)])
        apply(item: item, brightness: brightness)
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(item: StudioButtonItem, brightness: Double = 1.0) {
        let dim = max(0.15, min(1.0, brightness))
        widthConstraint?.constant = CGFloat(max(32, min(200, item.width)))
        bezelColor = item.color.nsColor.oledDimmed(by: dim)

        let baseFg: NSColor = item.color.prefersDarkText ? NSColor(white: 0.08, alpha: 0.96) : NSColor.white
        let fgColor: NSColor = item.color.prefersDarkText
            ? baseFg
            : baseFg.oledDimmed(by: max(0.28, dim))
        let iconSide: CGFloat = item.iconOnly ? 20 : 16

        if let data = item.customIconData, let resized = IconHelper.resizedImage(from: data, size: iconSide, brightness: dim) {
            self.image = resized
            self.contentTintColor = nil
        } else if let sym = NSImage(systemSymbolName: item.sfSymbol, accessibilityDescription: item.title) {
            let cfg = NSImage.SymbolConfiguration(pointSize: item.iconOnly ? 14 : 12, weight: .semibold)
            let tinted = (sym.withSymbolConfiguration(cfg) ?? sym).copy() as! NSImage
            tinted.isTemplate = true
            self.image = tinted
            self.contentTintColor = fgColor
        }

        if item.iconOnly {
            self.title = ""
            self.attributedTitle = NSAttributedString(string: "")
            self.imagePosition = .imageOnly
        } else {
            let attrs: [NSAttributedString.Key: Any] = [
                .foregroundColor: fgColor,
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold)
            ]
            self.attributedTitle = NSAttributedString(string: " " + item.title, attributes: attrs)
            self.imagePosition = .imageLeading
        }
    }

    @objc private func handleClick() { onTap?() }
}

final class RightActionButton: NSButton {
    var onTap: (() -> Void)?
    var widthConstraint: NSLayoutConstraint?

    override var bezelColor: NSColor? {
        didSet {
            if let cell = self.cell as? PremiumKeycapCell, let c = bezelColor {
                cell.keycapColor = c
                needsDisplay = true
            }
        }
    }

    init(width: CGFloat, onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)
        let customCell = PremiumKeycapCell()
        customCell.bezelStyle = .rounded
        customCell.isBordered = true
        self.cell = customCell
        translatesAutoresizingMaskIntoConstraints = false
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        self.target = self
        self.action = #selector(handleClick)
        let wc = widthAnchor.constraint(equalToConstant: max(30, min(180, width)))
        widthConstraint = wc
        NSLayoutConstraint.activate([wc, heightAnchor.constraint(equalToConstant: 30)])
    }

    required init?(coder: NSCoder) { fatalError() }
    @objc private func handleClick() { onTap?() }
}

// MARK: - Smooth Pixel-Scrolling Marquee Media Pill (Now Playing)

final class MarqueeMediaTouchView: NSView {
    var onTap: (() -> Void)?
    var widthConstraint: NSLayoutConstraint?

    private var trackTitle: String = "Música"
    private var isPlaying: Bool = false
    private var iconOnly: Bool = false
    private var symbolName: String = "music.note"
    private var bgColor: NSColor = NSColor(white: 0.20, alpha: 1.0)
    private var fgColor: NSColor = NSColor.white

    private var scrollOffset: CGFloat = 0
    private var pauseHold: Double = 0.8
    private var isPressed: Bool = false
    private var timer: Timer?
    private var lastTick: CFTimeInterval = CACurrentMediaTime()

    init(width: CGFloat, onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        allowedTouchTypes = [.direct]
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.masksToBounds = true
        let wc = widthAnchor.constraint(equalToConstant: max(30, min(200, width)))
        widthConstraint = wc
        NSLayoutConstraint.activate([wc, heightAnchor.constraint(equalToConstant: 30)])
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(width: CGFloat, title: String, playing: Bool, iconOnly: Bool, symbol: String, bg: NSColor, fg: NSColor) {
        widthConstraint?.constant = max(30, min(200, width))
        if title != trackTitle {
            trackTitle = title
            scrollOffset = 0
            pauseHold = 0.9
        }
        isPlaying = playing
        self.iconOnly = iconOnly
        symbolName = symbol
        bgColor = bg
        fgColor = fg
        updateTimerState()
        needsDisplay = true
    }

    private func textAttributes() -> [NSAttributedString.Key: Any] {
        [
            .font: NSFont.systemFont(ofSize: 11.5, weight: .semibold),
            .foregroundColor: fgColor
        ]
    }

    private func needsScrolling() -> Bool {
        guard isPlaying, !iconOnly else { return false }
        let availW = max(10, bounds.width - 30)
        let textW = (trackTitle as NSString).size(withAttributes: textAttributes()).width
        return textW > availW - 2
    }

    func updateTimerState() {
        if window != nil && needsScrolling() {
            startTimer()
        } else {
            stopTimer()
            scrollOffset = 0
        }
    }

    private func startTimer() {
        guard timer == nil else { return }
        lastTick = CACurrentMediaTime()
        let t = Timer(timeInterval: 1.0 / 28.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = CACurrentMediaTime()
            let dt = min(0.08, max(0.005, now - self.lastTick))
            self.lastTick = now
            if self.pauseHold > 0 {
                self.pauseHold -= dt
                return
            }
            let attrs = self.textAttributes()
            let textW = (self.trackTitle as NSString).size(withAttributes: attrs).width
            let sepW = ("   •   " as NSString).size(withAttributes: attrs).width
            let cycleW = max(20, textW + sepW)
            self.scrollOffset += CGFloat(dt * 28.0)
            if self.scrollOffset >= cycleW {
                self.scrollOffset -= cycleW
                self.pauseHold = 0.7
            }
            self.needsDisplay = true
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateTimerState()
    }

    override func layout() {
        super.layout()
        updateTimerState()
    }

    override func touchesBegan(with event: NSEvent) {
        isPressed = true
        needsDisplay = true
        onTap?()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            self?.isPressed = false
            self?.needsDisplay = true
        }
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        needsDisplay = true
        onTap?()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            self?.isPressed = false
            self?.needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let rect = bounds
        guard rect.width > 8 && rect.height > 4 else { return }

        // Sculpted Touch Bar keycap background matching all buttons
        TouchBarKeycapRenderer.drawKeycap(in: rect, ctx: ctx, baseColor: bgColor, isPressed: isPressed, isFlipped: isFlipped)

        // Icon rendering helper
        let drawIcon: (CGPoint) -> Void = { pt in
            if let base = NSImage(systemSymbolName: self.symbolName, accessibilityDescription: nil) {
                let cfg = NSImage.SymbolConfiguration(pointSize: 12.5, weight: .semibold)
                if let img = base.withSymbolConfiguration(cfg)?.copy() as? NSImage {
                    img.isTemplate = true
                    let tinted = NSImage(size: img.size)
                    tinted.lockFocus()
                    self.fgColor.set()
                    let r = NSRect(origin: .zero, size: img.size)
                    img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1.0)
                    r.fill(using: .sourceAtop)
                    tinted.unlockFocus()
                    tinted.draw(at: NSPoint(x: pt.x - img.size.width / 2, y: pt.y - img.size.height / 2), from: .zero, operation: .sourceOver, fraction: 1.0)
                }
            }
        }

        if iconOnly || rect.width < 46 {
            drawIcon(CGPoint(x: rect.midX, y: rect.midY))
            return
        }

        // Left-pinned music icon
        drawIcon(CGPoint(x: 13.5, y: rect.midY))

        // Clipped scrolling marquee text region
        let textX: CGFloat = 24
        let textRect = CGRect(x: textX, y: 0, width: max(8, rect.width - textX - 6), height: rect.height)
        ctx.saveGState()
        ctx.clip(to: textRect)

        let attrs = textAttributes()
        let titleAttr = NSAttributedString(string: trackTitle, attributes: attrs)
        let titleSz = titleAttr.size()
        let drawY = (rect.height - titleSz.height) / 2.0

        if titleSz.width <= textRect.width {
            titleAttr.draw(at: CGPoint(x: textX + 1, y: drawY))
        } else {
            let fullUnit = NSAttributedString(string: trackTitle + "   •   ", attributes: attrs)
            let cycleW = fullUnit.size().width
            let x1 = textX - scrollOffset
            fullUnit.draw(at: CGPoint(x: x1, y: drawY))
            if x1 + cycleW < textRect.maxX {
                titleAttr.draw(at: CGPoint(x: x1 + cycleW, y: drawY))
            }
        }
        ctx.restoreGState()
    }
}

// MARK: - Touch Bar Idle Animation Canvas View

final class IdleAnimationTouchBarView: NSView {
    var config: IdleAnimationConfig {
        didSet { needsDisplay = true }
    }
    var onWake: (() -> Void)?
    var batteryText: String = ""
    var clockFormat: ClockFormatOption = .h24 {
        didSet { needsDisplay = true }
    }
    var brightnessFactor: Double = 1.0 {
        didSet { needsDisplay = true }
    }

    private var timer: Timer?
    private var phase: Double = 0.0
    private var lastTick: CFTimeInterval = CACurrentMediaTime()

    private struct StarParticle {
        var x: Double
        var y: Double
        var radius: Double
        var speedX: Double
        var phaseOffset: Double
        var colorIdx: Int
    }
    private var particles: [StarParticle] = []

    init(config: IdleAnimationConfig, onWake: (() -> Void)? = nil) {
        self.config = config
        self.onWake = onWake
        super.init(frame: .zero)
        allowedTouchTypes = [.direct]
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.masksToBounds = true
        seedParticles()
        startAnimating()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func seedParticles() {
        particles = (0..<46).map { i in
            let seed = Double(i) * 1.61803398875
            return StarParticle(
                x: (seed.truncatingRemainder(dividingBy: 1.0)),
                y: 0.14 + 0.72 * ((seed * 3.7).truncatingRemainder(dividingBy: 1.0)),
                radius: 1.3 + 2.4 * ((seed * 5.3).truncatingRemainder(dividingBy: 1.0)),
                speedX: 0.012 + 0.028 * ((seed * 2.1).truncatingRemainder(dividingBy: 1.0)),
                phaseOffset: Double(i) * 0.73,
                colorIdx: i % 4
            )
        }
    }

    func startAnimating() {
        guard timer == nil else { return }
        lastTick = CACurrentMediaTime()
        let t = Timer(timeInterval: 1.0 / 28.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = CACurrentMediaTime()
            let dt = min(0.1, max(0.005, now - self.lastTick))
            self.lastTick = now
            self.phase += dt * self.config.speed
            self.needsDisplay = true
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stopAnimating() {
        timer?.invalidate()
        timer = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            stopAnimating()
        } else {
            startAnimating()
        }
    }

    override func touchesBegan(with event: NSEvent) {
        onWake?()
    }

    override func mouseDown(with event: NSEvent) {
        onWake?()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let rect = bounds
        guard rect.width > 10 && rect.height > 4 else { return }

        let pal = config.palette
        let cols = pal.colors
        ctx.setFillColor(pal.backgroundNSColor.cgColor)
        ctx.fill(rect)

        switch config.style {
        case .aurora:
            drawAurora(ctx: ctx, rect: rect, cols: cols, isLight: pal.isLightBackground)
        case .waves:
            drawWaves(ctx: ctx, rect: rect, cols: cols, isLight: pal.isLightBackground)
        case .stars:
            drawStars(ctx: ctx, rect: rect, cols: cols, isLight: pal.isLightBackground)
        case .pulse:
            drawPulseBars(ctx: ctx, rect: rect, cols: cols, isLight: pal.isLightBackground)
        case .zenClock:
            drawZenClock(ctx: ctx, rect: rect, cols: cols, isLight: pal.isLightBackground)
        }

        if config.showClockOverlay && config.style != .zenClock {
            drawCenterClockPill(ctx: ctx, rect: rect, isLight: pal.isLightBackground)
        }

        // Apply OLED dimming veil cleanly across the idle canvas
        let dim = max(0.15, min(1.0, brightnessFactor))
        if dim < 0.995 {
            ctx.setFillColor(NSColor.black.withAlphaComponent(CGFloat(1.0 - dim)).cgColor)
            ctx.fill(rect)
        }
    }

    private func drawAurora(ctx: CGContext, rect: NSRect, cols: [NSColor], isLight: Bool) {
        let w = rect.width
        let h = rect.height
        let t = phase

        // 4 softly drifting glowing aurora clouds across the strip
        for i in 0..<4 {
            let fi = Double(i)
            let cx = w * (0.14 + 0.72 * (0.5 + 0.5 * sin(t * (0.42 + fi * 0.13) + fi * 1.7)))
            let cy = h * (0.35 + 0.30 * cos(t * (0.55 + fi * 0.11) + fi * 2.3))
            let rx = w * (0.24 + 0.08 * sin(t * 0.6 + fi))
            let alpha: CGFloat = isLight ? 0.52 : 0.72
            let c1 = cols[i % cols.count].withAlphaComponent(alpha).cgColor
            let c2 = cols[i % cols.count].withAlphaComponent(0.0).cgColor
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [c1, c2] as CFArray, locations: [0.0, 1.0]) {
                ctx.saveGState()
                ctx.translateBy(x: cx, y: cy)
                ctx.scaleBy(x: 1.0, y: max(0.15, (h * 1.15) / max(1, rx)))
                ctx.drawRadialGradient(grad, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: rx, options: [])
                ctx.restoreGState()
            }
        }

        // Subtle shimmering highlight ribbon
        ctx.saveGState()
        let ribbon = CGMutablePath()
        let steps = 64
        for s in 0...steps {
            let frac = Double(s) / Double(steps)
            let x = CGFloat(frac) * w
            let y = h * 0.5 + CGFloat(sin(frac * 7.0 + t * 1.4) * 5.0 + cos(frac * 13.0 - t * 0.9) * 2.5)
            if s == 0 { ribbon.move(to: CGPoint(x: x, y: y)) } else { ribbon.addLine(to: CGPoint(x: x, y: y)) }
        }
        ctx.addPath(ribbon)
        ctx.setStrokeColor((isLight ? NSColor.white : cols[0]).withAlphaComponent(isLight ? 0.55 : 0.42).cgColor)
        ctx.setLineWidth(1.6)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawWaves(ctx: CGContext, rect: NSRect, cols: [NSColor], isLight: Bool) {
        let w = rect.width
        let h = rect.height
        let t = phase
        let steps = 80

        for layerIdx in 0..<3 {
            let fl = Double(layerIdx)
            let path = CGMutablePath()
            for s in 0...steps {
                let frac = Double(s) / Double(steps)
                let x = CGFloat(frac) * w
                let freq = 6.0 + fl * 3.2
                let speed = (layerIdx % 2 == 0 ? 1.5 : -1.2) * (1.0 + fl * 0.25)
                let amp = (h * 0.26) * (1.0 - fl * 0.18)
                let y = h * 0.5 + CGFloat(sin(frac * freq + t * speed + fl * 1.5)) * amp
                    + CGFloat(cos(frac * (freq * 0.5) - t * 0.8)) * (amp * 0.35)
                if s == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
            }

            // Soft glow stroke
            ctx.saveGState()
            ctx.addPath(path)
            ctx.setStrokeColor(cols[layerIdx % cols.count].withAlphaComponent(isLight ? 0.32 : 0.35).cgColor)
            ctx.setLineWidth(6.0 - CGFloat(layerIdx))
            ctx.setLineCap(.round)
            ctx.strokePath()

            ctx.addPath(path)
            ctx.setStrokeColor(cols[layerIdx % cols.count].withAlphaComponent(isLight ? 0.85 : 0.95).cgColor)
            ctx.setLineWidth(1.8)
            ctx.strokePath()
            ctx.restoreGState()
        }
    }

    private func drawStars(ctx: CGContext, rect: NSRect, cols: [NSColor], isLight: Bool) {
        let w = Double(rect.width)
        let h = Double(rect.height)
        let t = phase

        // Gentle background gradient sheen
        let cA = cols[0].withAlphaComponent(isLight ? 0.14 : 0.16).cgColor
        let cB = cols[1].withAlphaComponent(isLight ? 0.14 : 0.16).cgColor
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [cA, cB] as CFArray, locations: [0, 1]) {
            ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: rect.width, y: rect.height), options: [])
        }

        for p in particles {
            let px = (p.x + t * p.speedX).truncatingRemainder(dividingBy: 1.0)
            let x = CGFloat(px * w)
            let y = CGFloat((p.y + 0.08 * sin(t * 1.4 + p.phaseOffset)) * h)
            let twinkle = 0.25 + 0.75 * (0.5 + 0.5 * sin(t * 2.4 + p.phaseOffset))
            let r = CGFloat(p.radius * (0.8 + 0.35 * twinkle))
            let col = cols[p.colorIdx % cols.count]

            // Halo
            ctx.setFillColor(col.withAlphaComponent(CGFloat(twinkle) * (isLight ? 0.28 : 0.32)).cgColor)
            ctx.fillEllipse(in: CGRect(x: x - r * 2.1, y: y - r * 2.1, width: r * 4.2, height: r * 4.2))
            // Core
            ctx.setFillColor((isLight ? col : NSColor.white.blended(withFraction: 0.45, of: col) ?? col).withAlphaComponent(CGFloat(twinkle) * 0.92).cgColor)
            ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
    }

    private func drawPulseBars(ctx: CGContext, rect: NSRect, cols: [NSColor], isLight: Bool) {
        let w = rect.width
        let h = rect.height
        let t = phase
        let barW: CGFloat = 5
        let gap: CGFloat = 4
        let count = max(12, Int(w / (barW + gap)))
        let totalW = CGFloat(count) * (barW + gap) - gap
        let startX = (w - totalW) / 2.0

        for i in 0..<count {
            let frac = Double(i) / Double(max(1, count - 1))
            let wave1 = 0.5 + 0.5 * sin(frac * 10.0 + t * 2.2)
            let wave2 = 0.5 + 0.5 * cos(frac * 17.0 - t * 1.6)
            let envelope = 0.35 + 0.65 * sin(frac * .pi)
            let norm = max(0.14, min(0.92, (wave1 * 0.6 + wave2 * 0.4) * envelope))
            let bh = max(4, (h - 6) * CGFloat(norm))
            let bx = startX + CGFloat(i) * (barW + gap)
            let by = (h - bh) / 2.0

            let cIdx = Int(frac * Double(cols.count - 1))
            let nextIdx = min(cols.count - 1, cIdx + 1)
            let localT = CGFloat((frac * Double(cols.count - 1)) - Double(cIdx))
            let barCol = cols[cIdx].blended(withFraction: localT, of: cols[nextIdx]) ?? cols[cIdx]

            let barRect = CGRect(x: bx, y: by, width: barW, height: bh)
            let path = CGPath(roundedRect: barRect, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil)
            ctx.addPath(path)
            ctx.setFillColor(barCol.withAlphaComponent(isLight ? 0.85 : 0.90).cgColor)
            ctx.fillPath()
        }
    }

    private func drawZenClock(ctx: CGContext, rect: NSRect, cols: [NSColor], isLight: Bool) {
        let w = rect.width
        let h = rect.height
        let t = phase

        // Slow sweeping horizon glow bar at bottom
        let sweepX = w * CGFloat(0.5 + 0.42 * sin(t * 0.55))
        let glowW: CGFloat = min(280, w * 0.34)
        let cMid = cols[0].withAlphaComponent(isLight ? 0.65 : 0.78).cgColor
        let cEdge = cols[0].withAlphaComponent(0.0).cgColor
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [cEdge, cMid, cEdge] as CFArray, locations: [0, 0.5, 1]) {
            ctx.saveGState()
            ctx.clip(to: CGRect(x: 0, y: 1, width: w, height: 2.5))
            ctx.drawLinearGradient(grad, start: CGPoint(x: sweepX - glowW / 2, y: 2), end: CGPoint(x: sweepX + glowW / 2, y: 2), options: [])
            ctx.restoreGState()
        }

        // Centered time + date + subtle breathing dots
        let timeStr = clockFormat.formatted()
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "es_ES")
        fmt.dateFormat = "EEE d MMM"
        let dateStr = fmt.string(from: Date()).capitalized
        let text = batteryText.isEmpty ? "\(timeStr)  ·  \(dateStr)" : "\(timeStr)  ·  \(dateStr)  ·  \(batteryText)"

        let fg = isLight ? NSColor(white: 0.10, alpha: 0.92) : NSColor(white: 0.96, alpha: 0.94)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: fg
        ]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let sz = attrStr.size()
        let drawPt = CGPoint(x: (w - sz.width) / 2.0, y: (h - sz.height) / 2.0 + 0.5)
        attrStr.draw(at: drawPt)

        // Subtle breathing dots flanking the clock
        let pulseAlpha = CGFloat(0.35 + 0.65 * (0.5 + 0.5 * sin(t * 1.6)))
        ctx.setFillColor(cols[0].withAlphaComponent(pulseAlpha).cgColor)
        let dotY = h / 2.0 - 2.5
        ctx.fillEllipse(in: CGRect(x: drawPt.x - 16, y: dotY, width: 5, height: 5))
        ctx.fillEllipse(in: CGRect(x: drawPt.x + sz.width + 11, y: dotY, width: 5, height: 5))
    }

    private func drawCenterClockPill(ctx: CGContext, rect: NSRect, isLight: Bool) {
        let timeStr = clockFormat.formatted()
        let fg = isLight ? NSColor(white: 0.08, alpha: 0.94) : NSColor.white
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .bold),
            .foregroundColor: fg
        ]
        let attrStr = NSAttributedString(string: timeStr, attributes: attrs)
        let sz = attrStr.size()
        let pillW = sz.width + 18
        let pillH: CGFloat = 21
        let pillRect = CGRect(x: (rect.width - pillW) / 2.0, y: (rect.height - pillH) / 2.0, width: pillW, height: pillH)
        let pillPath = CGPath(roundedRect: pillRect, cornerWidth: pillH / 2, cornerHeight: pillH / 2, transform: nil)
        ctx.saveGState()
        ctx.addPath(pillPath)
        ctx.setFillColor((isLight ? NSColor.white.withAlphaComponent(0.76) : NSColor.black.withAlphaComponent(0.54)).cgColor)
        ctx.fillPath()
        ctx.restoreGState()
        attrStr.draw(at: CGPoint(x: (rect.width - sz.width) / 2.0, y: (rect.height - sz.height) / 2.0))
    }
}

struct IdleAnimationPreviewRepresentable: NSViewRepresentable {
    var config: IdleAnimationConfig
    var batteryText: String
    var clockFormat: ClockFormatOption = .h24

    func makeNSView(context: Context) -> IdleAnimationTouchBarView {
        let v = IdleAnimationTouchBarView(config: config)
        v.batteryText = batteryText
        v.clockFormat = clockFormat
        return v
    }

    func updateNSView(_ nsView: IdleAnimationTouchBarView, context: Context) {
        nsView.config = config
        nsView.batteryText = batteryText
        nsView.clockFormat = clockFormat
    }
}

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
    private var trayItemAdded = false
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
    private var micIsMuted: Bool = false
    private var pomoRunning: Bool = false
    private var pomoSecondsLeft: Int = 25 * 60
    private var lastCPUString: String = "--%"
    private var lastMediaInfo: (playing: Bool, title: String) = (false, "Música")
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

    func setupTrayToggle() {
        guard !trayItemAdded else { return }
        trayItemAdded = true

        let tray = NSCustomTouchBarItem(identifier: trayIdentifier)
        let btn = NSButton(image: NSImage(systemSymbolName: "slider.horizontal.below.rectangle", accessibilityDescription: "TouchBar Studio") ?? NSImage(), target: self, action: #selector(toggleFromTray))
        btn.bezelColor = NSColor(srgbRed: 0.39, green: 0.76, blue: 1.0, alpha: 1.0)
        tray.view = btn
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
            let count = min(4, max(1, store.clipboardHistory.count))
            for i in 0..<count {
                ids.append(NSTouchBarItem.Identifier("com.cristian.tb.clip.\(i)"))
            }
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
            store.statusMessage = "Vista previa de animación de reposo activa (toca la Touch Bar para salir)"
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
            store.statusMessage = "Touch Bar activa · Perfil «\(store.activeProfile?.name ?? "")»"
        }
    }

    func sync(from store: TouchBarStore, forceRePresent: Bool = false) {
        self.store = store
        setupTrayToggle()

        if !store.liveBarEnabled {
            dismiss()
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
                    let captured = item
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
                title: "Perfil",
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
            styleSymbolButton(backBtn, symbol: "chevron.left", text: "Volver", bg: pillBg, fg: pillFg, symSize: 12)
            item.view = backBtn
            return item
        }

        if identifier == volSliderID {
            let sliderItem = NSSliderTouchBarItem(identifier: identifier)
            sliderItem.label = "Volumen"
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
        if identifier.rawValue.hasPrefix(clipPrefix), let idx = Int(identifier.rawValue.dropFirst(clipPrefix.count)) {
            let item = NSCustomTouchBarItem(identifier: identifier)
            let slotW: CGFloat = store.keepControlStripOnRight ? 146 : 220
            let btn = RightActionButton(width: slotW) { [weak self, weak store] in
                guard let self, let store else { return }
                self.markUserInteraction()
                if store.clipboardHistory.indices.contains(idx) {
                    let txt = store.clipboardHistory[idx].text
                    self.closeInlineSlider()
                    store.copyClipboardEntry(txt, andPaste: true)
                } else {
                    self.closeInlineSlider()
                }
            }
            if store.clipboardHistory.indices.contains(idx) {
                let raw = store.clipboardHistory[idx].text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
                let preview = raw.count > 24 ? String(raw.prefix(23)) + "…" : raw
                styleSymbolButton(btn, symbol: "doc.on.clipboard", text: preview, bg: pillBg, fg: pillFg, symSize: 11.5)
            } else {
                styleSymbolButton(btn, symbol: "doc.on.clipboard", text: "Historial vacío", bg: pillBg, fg: pillFg, symSize: 11.5)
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
                styleSymbolButton(btn, symbol: "checkmark.circle.fill", text: "¡Todo listo!", bg: pillBg, fg: pillFg, symSize: 12)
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
        let captured = model
        let btn = ActionTouchButton(item: captured, brightness: dim) { [weak self, weak store] in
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
            let bg: NSColor
            let fg: NSColor
            if micIsMuted {
                bg = NSColor(srgbRed: 1.0, green: 0.36, blue: 0.34, alpha: 1.0).oledDimmed(by: dim)
                fg = NSColor.white.oledDimmed(by: max(0.28, dim))
            } else if widget.useCustomColor {
                bg = widget.customColor.nsColor.oledDimmed(by: dim)
                fg = widget.customColor.prefersDarkText ? NSColor(white: 0.08, alpha: 0.96) : NSColor.white.oledDimmed(by: max(0.28, dim))
            } else {
                bg = NSColor(srgbRed: 0.24, green: 0.78, blue: 0.44, alpha: 1.0).oledDimmed(by: dim)
                fg = NSColor.white.oledDimmed(by: max(0.28, dim))
            }
            let sym = micIsMuted ? "mic.slash.fill" : (widget.customSFSymbol.isEmpty ? "mic.fill" : widget.customSFSymbol)
            styleSymbolButton(btn, symbol: sym, text: nil, bg: bg, fg: fg, symSize: 13.5)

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
                store.statusMessage = "Falta permiso de Accesibilidad — actívalo en Reposo y Sistema"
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
            let s = widget.script
            if !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                DispatchQueue.global(qos: .userInitiated).async {
                    let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/zsh"); p.arguments = ["-c", s]; try? p.run()
                }
            }
        }
    }

    private func toggleMicLive() {
        micIsMuted.toggle()
        if let store { refreshWidgetsUI(store: store) }
        let targetVol = micIsMuted ? 0 : 85
        let msg = micIsMuted ? "Micrófono silenciado (0%)" : "Micrófono activo (85%)"
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", "set volume input volume \(targetVol)", "-e", "display notification \"\(msg)\" with title \"TouchBar Studio\""]
            try? p.run()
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

    func openClipboardOverlay() {
        guard let store else { return }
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
            styleSymbolButton(back, symbol: "chevron.left", text: "Volver", bg: inactiveBg, fg: inactiveFg, symSize: 12)
        }
        if let b = brtScreenBtn {
            let on = (brightnessTarget == .screen)
            styleSymbolButton(b, symbol: "display", text: compactMode ? nil : "Pantalla", bg: on ? activeBg : inactiveBg, fg: on ? activeFg : inactiveFg, symSize: 12)
        }
        if let b = brtBarBtn {
            let on = (brightnessTarget == .touchBar)
            styleSymbolButton(b, symbol: "sparkles", text: compactMode ? nil : "Barra", bg: on ? activeBg : inactiveBg, fg: on ? activeFg : inactiveFg, symSize: 12)
        }
        if let b = brtKbBtn {
            let on = (brightnessTarget == .keyboard)
            styleSymbolButton(b, symbol: "keyboard", text: compactMode ? nil : "Teclado", bg: on ? activeBg : inactiveBg, fg: on ? activeFg : inactiveFg, symSize: 12)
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
        let wantMic = activeKinds.contains(.mic)
        let wantBatt = activeKinds.contains(.battery) || store.idleConfig.enabled

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let cpuStr = wantCPU ? Self.readCPUUsage() : nil
            let mediaInfo = wantMedia ? Self.readNowPlaying() : nil
            let micMuted = wantMic ? (Self.readInputVolume() == 0) : nil
            let battInfo = wantBatt ? Self.currentBatteryInfo() : nil
            let clkStr = Self.currentClockText()

            Task { @MainActor in
                guard let self, let store = self.store else { return }
                if let c = cpuStr { self.lastCPUString = c }
                if let med = mediaInfo { self.lastMediaInfo = med }
                if let m = micMuted { self.micIsMuted = m }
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

    nonisolated static func readInputVolume() -> Int {
        Int(runOutput("/usr/bin/osascript", ["-e", "input volume of (get volume settings)"]).trimmingCharacters(in: .whitespacesAndNewlines)) ?? 85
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
            return (true, t.isEmpty ? "Reproduciendo" : t)
        }
        return (false, "Música")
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

// MARK: - Store

@MainActor
final class TouchBarStore: ObservableObject {
    @Published var profiles: [TouchBarProfile] = []
    @Published var activeProfileIndex: Int = 0
    @Published var selectedID: UUID?
    @Published var isEditingProfile: Bool = false

    @Published var rightWidgets: [RightWidgetItem] = []
    @Published var selectedRightID: UUID?
    @Published var idleConfig: IdleAnimationConfig = IdleAnimationConfig()
    @Published var isPreviewingIdle: Bool = false
    @Published var touchBarBrightness: Double = 1.0
    @Published var clockFormat: ClockFormatOption = .h24
    @Published var miniApps: MiniAppsConfig = MiniAppsConfig()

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

    @Published var clipboardHistory: [ClipboardEntry] = []
    private var lastObservedPasteboardCount: Int = NSPasteboard.general.changeCount

    @Published var newTodoText: String = ""

    @Published var weatherTemp: String = "--°"
    @Published var weatherCondition: String = "Actualizando…"
    @Published var weatherLocation: String = ""
    @Published var weatherSymbol: String = "cloud.sun.fill"
    private var weatherTickCounter: Int = 0

    @Published var barTheme: TouchBarSurfaceTheme = .light
    @Published var keepControlStripOnRight: Bool = false
    @Published var showProfileSwitcher: Bool = true
    @Published var showLiveMic: Bool = true
    @Published var showLivePomodoro: Bool = false
    @Published var showLiveCPU: Bool = false
    @Published var showLiveMedia: Bool = false
    @Published var showSliders: Bool = true
    @Published var showLiveBattery: Bool = true
    @Published var showLiveClock: Bool = true
    @Published var liveBarEnabled: Bool = true
    @Published var launchAtLogin: Bool = false
    @Published var accessibilityGranted: Bool = AXIsProcessTrusted()

    @Published var appAppearance: AppAppearanceMode = .light
    @Published var selectedTab: Int = 0
    @Published var statusMessage: String = "TouchBar Studio 4.0 listo"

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
    private let configURL: URL = {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/TouchBarStudio")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("config.json")
    }()
    private let launchAgentURL: URL = {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/com.cristian.touchbar-studio.plist")
    }()

    init() {
        launchAtLogin = FileManager.default.fileExists(atPath: launchAgentURL.path)
        loadInstalledApps()
        loadMacShortcuts()
        loadConfig()
        pollClipboardIfNeeded()
        refreshWeather()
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

    func loadConfig() {
        if let data = try? Data(contentsOf: configURL) {
            if let v3 = try? JSONDecoder().decode(StudioConfigV3.self, from: data), !v3.profiles.isEmpty {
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
                if let rw = v3.rightWidgets, !rw.isEmpty {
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
                return
            }
            // Migrate existing v2 buttons cleanly into Profile 1 ("Principal")!
            if let v2 = try? JSONDecoder().decode(LegacyStudioConfigV2.self, from: data), !v2.buttons.isEmpty {
                let p1 = TouchBarProfile(name: "Principal", sfSymbol: "sparkles", buttons: v2.buttons)
                profiles = [p1, makeMeetingsProfile(), makeWindowsDevProfile()]
                activeProfileIndex = 0
                barTheme = v2.barTheme ?? .light
                keepControlStripOnRight = v2.keepControlStripOnRight ?? false
                showLiveClock = v2.showLiveClock ?? true
                showLiveBattery = v2.showLiveBattery ?? true
                liveBarEnabled = true
                appAppearance = v2.appAppearance ?? .light
                rightWidgets = makeMigratedRightWidgets(
                    media: false, cpu: false, pomo: false,
                    mic: true, sliders: true,
                    battery: showLiveBattery, clock: showLiveClock
                )
                idleConfig = IdleAnimationConfig()
                selectedID = currentButtons.first?.id
                selectedRightID = rightWidgets.first?.id
                saveConfigImmediate()
                return
            }
        }

        // Fresh default profiles
        profiles = [makePrimaryProfile(), makeMeetingsProfile(), makeWindowsDevProfile()]
        activeProfileIndex = 0
        rightWidgets = makeMigratedRightWidgets(media: false, cpu: false, pomo: false, mic: true, sliders: true, battery: true, clock: true)
        idleConfig = IdleAnimationConfig()
        selectedID = currentButtons.first?.id
        selectedRightID = rightWidgets.first?.id
        saveConfigImmediate()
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
        btns.append(StudioButtonItem(title: "Sistema", color: RGBAColor(r: 0.39, g: 0.76, b: 1.0), sfSymbol: "cpu", iconOnly: false, width: 88, kind: .customScript, script: """
#!/bin/zsh
CPU=$(top -l 1 -n 0 | awk '/CPU usage/ {print $3 " usr, " $7 " libre"}')
MEM=$(memory_pressure 2>/dev/null | awk -F': ' '/System-wide memory free percentage/ {print $2}')
BATT=$(pmset -g batt | awk -F'\t' 'NR==2 {print $2}')
IP=$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || echo "Sin IP")
BTN=$(osascript - "CPU: ${CPU}\nRAM libre: ${MEM}\nBatería: ${BATT}\nIP: ${IP}" -e 'on run argv' -e 'set r to display dialog (item 1 of argv) with title "Estado del Sistema" buttons {"Abrir Monitor", "Cerrar"} default button "Cerrar" giving up after 18' -e 'return button returned of r' -e 'end run')
[ "$BTN" = "Abrir Monitor" ] && open -a "Activity Monitor"
"""))
        btns.append(StudioButtonItem(title: "Terminal", color: RGBAColor(r: 0.49, g: 0.91, b: 0.67), sfSymbol: "terminal.fill", iconOnly: false, width: 88, kind: .app, targetValue: "Terminal"))
        btns.append(StudioButtonItem(title: "Tema", color: RGBAColor(r: 1.0, g: 0.81, b: 0.44), sfSymbol: "circle.lefthalf.filled", iconOnly: true, width: 40, kind: .customScript, script: "#!/bin/zsh\nosascript -e 'tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode'\n"))
        btns.append(StudioButtonItem(title: "Corregir", color: RGBAColor(r: 0.69, g: 0.66, b: 1.0), sfSymbol: "textformat.abc.dottedunderline", iconOnly: false, width: 84, kind: .customScript, script: "#builtin:autocorrect"))
        return TouchBarProfile(name: "Principal", sfSymbol: "sparkles", buttons: btns)
    }

    private func makeMeetingsProfile() -> TouchBarProfile {
        var btns: [StudioButtonItem] = []
        var notes = StudioButtonItem(title: "Notas", color: RGBAColor(r: 1.0, g: 0.86, b: 0.48), sfSymbol: "note.text", customIconBase64: IconHelper.appIconPNG(appNameOrPath: "Notes")?.base64EncodedString(), iconOnly: false, width: 86, kind: .app, targetValue: "Notes")
        notes.rebuildScriptFromShortcut(); btns.append(notes)
        btns.append(StudioButtonItem(title: "Captura", color: RGBAColor(r: 0.39, g: 0.76, b: 1.0), sfSymbol: "camera.fill", iconOnly: false, width: 88, kind: .customScript, script: "#!/bin/zsh\nopen -a Screenshot\n"))
        if macShortcuts.contains("WhatsApp") {
            var wa = StudioButtonItem(title: "WhatsApp", color: RGBAColor(r: 0.49, g: 0.91, b: 0.67), sfSymbol: "bolt.fill", iconOnly: false, width: 96, kind: .macShortcut, targetValue: "WhatsApp")
            wa.rebuildScriptFromShortcut(); btns.append(wa)
        }
        btns.append(StudioButtonItem(title: "Bloquear", color: RGBAColor(r: 1.0, g: 0.54, b: 0.50), sfSymbol: "lock.fill", iconOnly: false, width: 88, kind: .customScript, script: "#builtin:lock"))
        return TouchBarProfile(name: "Reuniones", sfSymbol: "video.fill", buttons: btns)
    }

    private func makeWindowsDevProfile() -> TouchBarProfile {
        var left = StudioButtonItem(title: "Izq", color: RGBAColor(r: 0.39, g: 0.76, b: 1.0), sfSymbol: "rectangle.lefthalf.filled", iconOnly: false, width: 64, kind: .windowAction, targetValue: WindowSnapAction.leftHalf.rawValue)
        left.rebuildScriptFromShortcut()
        var right = StudioButtonItem(title: "Der", color: RGBAColor(r: 0.69, g: 0.66, b: 1.0), sfSymbol: "rectangle.righthalf.filled", iconOnly: false, width: 64, kind: .windowAction, targetValue: WindowSnapAction.rightHalf.rawValue)
        right.rebuildScriptFromShortcut()
        var maxW = StudioButtonItem(title: "Max", color: RGBAColor(r: 0.49, g: 0.91, b: 0.67), sfSymbol: "rectangle.fill", iconOnly: false, width: 64, kind: .windowAction, targetValue: WindowSnapAction.maximize.rawValue)
        maxW.rebuildScriptFromShortcut()
        var center = StudioButtonItem(title: "Centro", color: RGBAColor(r: 1.0, g: 0.81, b: 0.44), sfSymbol: "rectangle.center.inset.filled", iconOnly: false, width: 76, kind: .windowAction, targetValue: WindowSnapAction.center.rawValue)
        center.rebuildScriptFromShortcut()
        let ipBtn = StudioButtonItem(title: "Copiar IP", color: RGBAColor(r: 0.96, g: 0.96, b: 0.98), sfSymbol: "network", iconOnly: false, width: 92, kind: .customScript, script: """
#!/bin/zsh
IP=$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || echo "Sin IP")
printf "%s" "$IP" | pbcopy
osascript - "$IP" -e 'on run argv' -e 'display notification ("Copiada: " & item 1 of argv) with title "IP Local"' -e 'end run'
""")
        return TouchBarProfile(name: "Ventanas", sfSymbol: "macwindow.on.rectangle", buttons: [left, right, maxW, center, ipBtn])
    }

    func cycleNextProfile() {
        guard !profiles.isEmpty else { return }
        activeProfileIndex = (activeProfileIndex + 1) % profiles.count
        selectedID = currentButtons.first?.id
        syncLiveBar(forceRePresent: true)
        statusMessage = "Perfil activo: \(activeProfile?.name ?? "")"
    }

    func selectProfile(_ idx: Int) {
        guard profiles.indices.contains(idx) else { return }
        activeProfileIndex = idx
        selectedID = currentButtons.first?.id
        syncLiveBar(forceRePresent: true)
        statusMessage = "Perfil activo: \(profiles[idx].name)"
    }

    func addProfile() {
        let p = TouchBarProfile(name: "Perfil \(profiles.count + 1)", sfSymbol: "star.fill", buttons: [])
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
        statusMessage = "Perfil duplicado: «\(dup.name)»"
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
        alert.messageText = "¿Eliminar el perfil «\(p.name)»?"
        alert.informativeText = "Se eliminarán los botones configurados en este perfil."
        alert.addButton(withTitle: "Eliminar")
        alert.addButton(withTitle: "Cancelar")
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
            statusMessage = "Inicio automático activado (arrancará en segundo plano con macOS)"
        } else {
            try? FileManager.default.removeItem(at: launchAgentURL)
            statusMessage = "Inicio automático desactivado"
        }
    }

    func exportConfigJSON() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "TouchBarStudio-Backup.json"
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url {
            saveConfigImmediate()
            if let data = try? Data(contentsOf: configURL) {
                try? data.write(to: url)
                statusMessage = "Configuración exportada a \(url.lastPathComponent)"
            }
        }
    }

    func importConfigJSON() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url,
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(StudioConfigV3.self, from: data),
           !decoded.profiles.isEmpty {
            try? data.write(to: configURL)
            loadConfig()
            syncLiveBar(forceRePresent: true)
            statusMessage = "Configuración importada desde \(url.lastPathComponent)"
        }
    }

    func saveConfigImmediate() {
        let cfg = StudioConfigV3(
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
            clockFormat: clockFormat
        )
        if let data = try? JSONEncoder().encode(cfg) {
            try? data.write(to: configURL)
        }
    }

    func scheduleSave() {
        saveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.saveConfigImmediate() }
        }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: item)
    }

    func syncLiveBar(forceRePresent: Bool = false) {
        scheduleSave()
        LiveTouchBarEngine.shared.sync(from: self, forceRePresent: forceRePresent)
        statusMessage = liveBarEnabled
            ? "Touch Bar activa · Perfil «\(activeProfile?.name ?? "")» (\(barTheme.rawValue))"
            : "Barra personalizada en pausa (usando Touch Bar de macOS)"
    }

    func executeButton(_ item: StudioButtonItem) {
        statusMessage = "Ejecutado: «\(item.title)»"

        // Built-in zero-permission screen lock
        if item.script.trimmingCharacters(in: .whitespacesAndNewlines) == "#builtin:lock" || item.title.lowercased().contains("bloquear") {
            SystemTouchBarBridge.lockScreenNow()
            return
        }

        // Built-in 1-tap universal Spanish+English autocorrect (works in Electron/Antigravity/Chrome)
        if item.script.trimmingCharacters(in: .whitespacesAndNewlines) == "#builtin:autocorrect" {
            if !AXIsProcessTrusted() {
                statusMessage = "Falta permiso de Accesibilidad — actívalo en la pestaña Sistema"
                openAccessibilitySettings()
                return
            }
            AutocorrectHelper.runOnFocusedField { [weak self] msg in
                self?.statusMessage = msg
            }
            return
        }

        // Built-in zero-permission Screenshot app launch
        if item.script.contains("open -a Screenshot") {
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app"), configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
            return
        }

        // Check Accessibility before running window snap or hotkeys
        if item.kind == .windowAction || item.kind == .hotkey {
            accessibilityGranted = AXIsProcessTrusted()
            if !accessibilityGranted {
                statusMessage = "Falta permiso de Accesibilidad — actívalo en Reposo, Tema y Sistema"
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
                if let url = URL(string: u) { NSWorkspace.shared.open(url); return }
            }
        default: break
        }
        var copy = item
        if copy.kind != .customScript { copy.rebuildScriptFromShortcut() }
        let script = copy.script
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/zsh"); p.arguments = ["-c", script]; try? p.run()
        }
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
            title: "Corregir",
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
            item = StudioButtonItem(title: "Descargas", color: RGBAColor(r: 0.49, g: 0.91, b: 0.67), sfSymbol: "folder.fill", iconOnly: false, width: 96, kind: .fileOrFolder, targetValue: dl)
            item.rebuildScriptFromShortcut()
        case .webURL:
            item = StudioButtonItem(title: "YouTube", color: RGBAColor(r: 1.0, g: 0.54, b: 0.50), sfSymbol: "globe", iconOnly: false, width: 92, kind: .webURL, targetValue: "https://youtube.com")
            item.rebuildScriptFromShortcut()
        case .hotkey:
            item = StudioButtonItem(title: "⌘C", color: RGBAColor(r: 1.0, g: 0.81, b: 0.44), sfSymbol: "keyboard", iconOnly: false, width: 62, kind: .hotkey, hotkeyKey: "c", hotkeyCmd: true)
            item.rebuildScriptFromShortcut()
        case .windowAction:
            item = StudioButtonItem(title: "Mitad Izq", color: RGBAColor(r: 0.39, g: 0.76, b: 1.0), sfSymbol: WindowSnapAction.leftHalf.sfSymbol, iconOnly: false, width: 88, kind: .windowAction, targetValue: WindowSnapAction.leftHalf.rawValue)
            item.rebuildScriptFromShortcut()
        case .macShortcut:
            let sc = macShortcuts.first ?? "WhatsApp"
            item = StudioButtonItem(title: sc, color: RGBAColor(r: 0.69, g: 0.66, b: 1.0), sfSymbol: "bolt.fill", iconOnly: false, width: 96, kind: .macShortcut, targetValue: sc)
            item.rebuildScriptFromShortcut()
        case .customScript:
            item = StudioButtonItem(title: "Acción", color: RGBAColor(r: 0.39, g: 0.76, b: 1.0), sfSymbol: "terminal.fill", iconOnly: false, width: 88, kind: .customScript, script: "#!/bin/zsh\nosascript -e 'display notification \"Listo\" with title \"TouchBar Studio\"'\n")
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
            item.customTitle = "Acción"
            item.script = "#!/bin/zsh\nosascript -e 'display notification \"Listo\" with title \"TouchBar Studio\"'\n"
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
        statusMessage = "Barra derecha restaurada a valores por defecto"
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
            statusMessage = "Pomodoro en pausa (\(formattedPomo()))"
        } else {
            if pomoSecondsLeft <= 0 {
                pomoSecondsLeft = (pomoIsBreak ? miniApps.pomoBreakMinutes : miniApps.pomoWorkMinutes) * 60
            }
            pomoRunning = true
            statusMessage = pomoIsBreak ? "Descanso iniciado (\(formattedPomo()))" : "Pomodoro en foco (\(formattedPomo()))"
        }
        LiveTouchBarEngine.shared.refreshWidgetsUI(store: self)
    }

    func pomoReset() {
        pomoRunning = false
        pomoFlashTicksLeft = 0
        pomoAlertFlash = false
        pomoSecondsLeft = max(1, pomoIsBreak ? miniApps.pomoBreakMinutes : miniApps.pomoWorkMinutes) * 60
        statusMessage = "Pomodoro reiniciado (\(formattedPomo()))"
        LiveTouchBarEngine.shared.refreshWidgetsUI(store: self)
    }

    func pomoSwitchPhase() {
        pomoRunning = false
        pomoFlashTicksLeft = 0
        pomoAlertFlash = false
        pomoIsBreak.toggle()
        pomoSecondsLeft = max(1, pomoIsBreak ? miniApps.pomoBreakMinutes : miniApps.pomoWorkMinutes) * 60
        statusMessage = pomoIsBreak ? "Modo Descanso (\(miniApps.pomoBreakMinutes) min)" : "Modo Trabajo (\(miniApps.pomoWorkMinutes) min)"
        LiveTouchBarEngine.shared.refreshWidgetsUI(store: self)
    }

    func toggleCaffeine() {
        if caffeineActive {
            stopCaffeine()
            statusMessage = "Cafeína desactivada (reposo normal de macOS)"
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
            statusMessage = "Mac despierto por \(miniApps.caffeineDurationMinutes) min ☕"
        } else {
            p.arguments = ["-di"]
            caffeineEndsAt = nil
            statusMessage = "Mac despierto indefinidamente ☕"
        }
        do {
            try p.run()
            caffeineProcess = p
            caffeineActive = true
        } catch {
            caffeineActive = false
            statusMessage = "No se pudo iniciar caffeinate"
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
        guard caffeineActive else { return "Inactivo" }
        guard let end = caffeineEndsAt else { return "Activo (sin límite)" }
        let rem = max(0, Int(end.timeIntervalSinceNow))
        let m = rem / 60
        let s = rem % 60
        return String(format: "Activo (%02d:%02d)", m, s)
    }

    func formattedStopwatch() -> String {
        let h = stopwatchSeconds / 3600
        let m = (stopwatchSeconds % 3600) / 60
        let s = stopwatchSeconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    func stopwatchToggle() {
        stopwatchRunning.toggle()
        statusMessage = stopwatchRunning ? "Cronómetro en marcha" : "Cronómetro en pausa (\(formattedStopwatch()))"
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

    func pollClipboardIfNeeded() {
        guard miniApps.clipboardHistoryEnabled else { return }
        let pb = NSPasteboard.general
        if pb.changeCount == lastObservedPasteboardCount && !clipboardHistory.isEmpty { return }
        lastObservedPasteboardCount = pb.changeCount
        guard let str = pb.string(forType: .string) else { return }
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 4000 else { return }
        clipboardHistory.removeAll { $0.text == str }
        clipboardHistory.insert(ClipboardEntry(text: str), at: 0)
        if clipboardHistory.count > 16 { clipboardHistory.removeLast() }
    }

    func copyClipboardEntry(_ text: String, andPaste: Bool) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        lastObservedPasteboardCount = pb.changeCount
        clipboardHistory.removeAll { $0.text == text }
        clipboardHistory.insert(ClipboardEntry(text: text), at: 0)
        if andPaste && AXIsProcessTrusted() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                _ = WindowSnapHelper.postHotkey(key: "v", cmd: true, shift: false, opt: false, ctrl: false)
            }
            statusMessage = "Pegado desde el historial del portapapeles"
        } else {
            statusMessage = "Copiado al portapapeles"
        }
    }

    func clearClipboardHistory() {
        clipboardHistory.removeAll()
        statusMessage = "Historial del portapapeles limpiado"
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
        guard let first = pending.first else { return "Sin tareas" }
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
                        self.statusMessage = "Clima en \(loc): \(self.weatherTemp) · \(cond)"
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
                let notifTitle = finishedWork ? "Pomodoro completado" : "Descanso terminado"
                let notifBody = finishedWork ? "¡Excelente foco! Tómate \(miniApps.pomoBreakMinutes) min de descanso." : "¡Listo para otra sesión de \(miniApps.pomoWorkMinutes) min!"
                DispatchQueue.global(qos: .utility).async {
                    let p = Process()
                    p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                    p.arguments = ["-e", "display notification \"\(notifBody)\" with title \"\(notifTitle)\""]
                    try? p.run()
                }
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
                statusMessage = "Temporizador de Cafeína finalizado"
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
}

// MARK: - SwiftUI Interface

// MARK: - Apple-Grade Design System Components (Zero @State, Pure SwiftUI)

struct PremiumPressStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .opacity(configuration.isPressed ? 0.86 : 1.0)
            .animation(.spring(response: 0.18, dampingFraction: 1.0), value: configuration.isPressed)
    }
}

struct StudioCard<Content: View>: View {
    var cornerRadius: CGFloat = 14
    var padding: CGFloat = 12
    var accentTint: Color? = nil
    let content: Content

    init(cornerRadius: CGFloat = 14, padding: CGFloat = 12, accentTint: Color? = nil, @ViewBuilder content: () -> Content) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.accentTint = accentTint
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.regularMaterial)
                    if let tint = accentTint {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [tint.opacity(0.11), tint.opacity(0.02), Color.clear],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.28), Color.white.opacity(0.08), Color.black.opacity(0.08)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            )
            .shadow(color: Color.black.opacity(0.07), radius: 10, x: 0, y: 4)
    }
}

struct StudioSectionLabel: View {
    let text: String
    var symbol: String? = nil
    var body: some View {
        HStack(spacing: 5) {
            if let s = symbol {
                Image(systemName: s)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.2)
                .foregroundStyle(.secondary)
        }
    }
}

struct StudioColorSwatchGrid: View {
    let selectedColor: RGBAColor
    let onSelect: (RGBAColor) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 6), spacing: 7) {
            ForEach(RGBAColor.presets, id: \.0) { name, rgb in
                let isSel = abs(selectedColor.r - rgb.r) < 0.03 && abs(selectedColor.g - rgb.g) < 0.03 && abs(selectedColor.b - rgb.b) < 0.03
                Button { onSelect(rgb) } label: {
                    VStack(spacing: 3) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [rgb.swiftColor.opacity(0.95), rgb.swiftColor],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(height: 22)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(
                                            LinearGradient(
                                                colors: [Color.white.opacity(0.45), Color.black.opacity(0.14)],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            ),
                                            lineWidth: 0.8
                                        )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .stroke(isSel ? Color.accentColor : Color.clear, lineWidth: 2)
                                        .padding(-2)
                                )
                                .shadow(color: rgb.swiftColor.opacity(isSel ? 0.35 : 0.10), radius: isSel ? 4 : 2, y: 1)
                            if isSel {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(rgb.prefersDarkText ? Color.black.opacity(0.8) : .white)
                            }
                        }
                        Text(name)
                            .font(.system(size: 9, weight: isSel ? .semibold : .regular))
                            .lineLimit(1)
                            .foregroundStyle(isSel ? .primary : .secondary)
                    }
                }
                .buttonStyle(PremiumPressStyle(scale: 0.94))
            }
        }
    }
}

struct StudioKeycapSurface: View {
    let baseColor: Color
    let isLightColor: Bool
    let isSelected: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(baseColor)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(isLightColor ? 0.24 : 0.16), Color.clear, Color.black.opacity(isLightColor ? 0.06 : 0.18)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(isLightColor ? 0.60 : 0.26), Color.black.opacity(0.14)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
            if isSelected {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(Color.accentColor, lineWidth: 2)
                    .shadow(color: Color.accentColor.opacity(0.65), radius: 4)
            }
        }
    }
}

struct IconBadgeView: View {
    let item: StudioButtonItem
    let size: CGFloat
    var body: some View {
        if let data = item.customIconData, let img = NSImage(data: data) {
            Image(nsImage: img).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
                .shadow(color: Color.black.opacity(0.18), radius: 1.5, y: 0.5)
        } else {
            Image(systemName: item.sfSymbol).font(.system(size: size * 0.78, weight: .semibold))
                .foregroundStyle(item.color.prefersDarkText ? Color.black.opacity(0.88) : Color.white)
        }
    }
}

struct LiveTouchBarPreviewBar: View {
    @ObservedObject var store: TouchBarStore

    private var visibleRightWidgets: [RightWidgetItem] {
        store.rightWidgets.filter { item in
            guard item.enabled else { return false }
            if item.kind == .close && store.keepControlStripOnRight { return false }
            return true
        }
    }

    var body: some View {
        StudioCard(cornerRadius: 15, padding: 11) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(store.liveBarEnabled ? Color.green : Color.secondary.opacity(0.4))
                            .frame(width: 7, height: 7)
                            .shadow(color: store.liveBarEnabled ? Color.green.opacity(0.6) : .clear, radius: 3)
                        Text(store.liveBarEnabled ? "Touch Bar en vivo" : "En pausa")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }

                    // Profile switcher pills
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            ForEach(store.profiles.indices, id: \.self) { idx in
                                let prof = store.profiles[idx]
                                let isAct = (store.activeProfileIndex == idx)
                                let pillBg: Color = isAct
                                    ? (prof.effectiveUseCustomColor ? prof.effectiveColor.swiftColor : Color.accentColor)
                                    : Color.primary.opacity(0.06)
                                let pillFg: Color = isAct
                                    ? (prof.effectiveUseCustomColor ? (prof.effectiveColor.prefersDarkText ? .black : .white) : .white)
                                    : .primary
                                Button {
                                    store.selectProfile(idx)
                                } label: {
                                    HStack(spacing: 4) {
                                        if let data = prof.customIconData, let img = NSImage(data: data) {
                                            Image(nsImage: img).resizable().aspectRatio(contentMode: .fit).frame(width: 12, height: 12).clipShape(RoundedRectangle(cornerRadius: 3))
                                        } else {
                                            Image(systemName: prof.sfSymbol).font(.system(size: 9.5, weight: .semibold))
                                        }
                                        Text(prof.name)
                                            .font(.system(size: 11, weight: isAct ? .semibold : .medium))
                                    }
                                    .padding(.horizontal, 9).padding(.vertical, 3.5)
                                    .background(pillBg, in: Capsule())
                                    .foregroundStyle(pillFg)
                                    .shadow(color: isAct ? pillBg.opacity(0.32) : .clear, radius: 4, y: 1)
                                }
                                .buttonStyle(PremiumPressStyle(scale: 0.95))
                            }
                            Button { store.addProfile() } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 21, height: 21)
                                    .background(Color.primary.opacity(0.06), in: Circle())
                            }
                            .buttonStyle(PremiumPressStyle())
                            .help("Crear nuevo perfil")
                        }
                    }

                    Spacer(minLength: 4)

                    Button {
                        store.toggleIdlePreview()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: store.isPreviewingIdle ? "stop.fill" : "sparkles")
                                .font(.system(size: 10, weight: .semibold))
                            Text(store.isPreviewingIdle ? "Salir reposo" : "Probar reposo")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background((store.isPreviewingIdle ? Color.orange : Color.purple).opacity(0.16), in: Capsule())
                        .foregroundStyle(store.isPreviewingIdle ? Color.orange : Color.purple)
                    }
                    .buttonStyle(PremiumPressStyle())

                    Toggle("Activa", isOn: Binding(
                        get: { store.liveBarEnabled },
                        set: { store.liveBarEnabled = $0; store.syncLiveBar(forceRePresent: true) }
                    ))
                    .toggleStyle(.switch).controlSize(.small)
                    .font(.system(size: 11, weight: .medium))
                }

                // Realistic Machined Dark-Aluminum MacBook Pro Touch Bar Hardware Deck
                HStack(spacing: 7) {
                    // Sculpted ESC key
                    Text("esc")
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.84))
                        .frame(width: 36, height: 32)
                        .background(
                            ZStack {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(LinearGradient(colors: [Color(white: 0.21), Color(white: 0.14)], startPoint: .top, endPoint: .bottom))
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                            }
                        )

                    if store.isPreviewingIdle {
                        IdleAnimationPreviewRepresentable(config: store.idleConfig, batteryText: "78%", clockFormat: store.clockFormat)
                            .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.7))
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 5) {
                                if store.showProfileSwitcher && store.profiles.count > 1, let prof = store.activeProfile {
                                    let pCol = prof.resolvedPillColor(barTheme: store.barTheme)
                                    let isSel = (store.selectedTab == 0 && store.isEditingProfile)
                                    Button {
                                        store.isEditingProfile = true
                                        store.selectedTab = 0
                                    } label: {
                                        HStack(spacing: prof.effectiveIconOnly ? 0 : 4) {
                                            if let data = prof.customIconData, let img = NSImage(data: data) {
                                                Image(nsImage: img).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                                                    .frame(width: prof.effectiveIconOnly ? 16 : 14, height: prof.effectiveIconOnly ? 16 : 14)
                                                    .clipShape(RoundedRectangle(cornerRadius: 3.5))
                                            } else {
                                                Image(systemName: prof.sfSymbol).font(.system(size: prof.effectiveIconOnly ? 12 : 10, weight: .semibold))
                                            }
                                            if !prof.effectiveIconOnly {
                                                Text(prof.name).font(.system(size: 10.5, weight: .semibold)).lineLimit(1)
                                            }
                                        }
                                        .foregroundStyle(pCol.prefersDarkText ? Color.black.opacity(0.88) : .white)
                                        .frame(width: CGFloat(max(34, min(160, prof.effectiveWidth))), height: 27)
                                        .background(StudioKeycapSurface(baseColor: pCol.swiftColor, isLightColor: pCol.prefersDarkText, isSelected: isSel))
                                    }
                                    .buttonStyle(PremiumPressStyle(scale: 0.95))
                                    .help("Clic para personalizar este perfil")
                                }

                                ForEach(store.currentButtons.filter { $0.enabled }) { item in
                                    let isSel = (store.selectedTab == 0 && !store.isEditingProfile && store.selectedID == item.id)
                                    Button {
                                        store.isEditingProfile = false
                                        store.selectedID = item.id
                                        store.selectedTab = 0
                                    } label: {
                                        HStack(spacing: item.iconOnly ? 0 : 4) {
                                            IconBadgeView(item: item, size: item.iconOnly ? 17 : 15)
                                            if !item.iconOnly {
                                                Text(item.title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                                            }
                                        }
                                        .foregroundStyle(item.color.prefersDarkText ? Color.black.opacity(0.88) : Color.white)
                                        .frame(width: CGFloat(max(32, min(200, item.width))), height: 27)
                                        .background(StudioKeycapSurface(baseColor: item.color.swiftColor, isLightColor: item.color.prefersDarkText, isSelected: isSel))
                                    }
                                    .buttonStyle(PremiumPressStyle(scale: 0.95))
                                }

                                Capsule()
                                    .fill(store.barTheme.isLight ? Color.black.opacity(0.14) : Color.white.opacity(0.18))
                                    .frame(width: 1.5, height: 16)
                                    .padding(.horizontal, 2)

                                ForEach(visibleRightWidgets) { w in
                                    let isSel = (store.selectedTab == 1 && store.selectedRightID == w.id)
                                    Button {
                                        store.selectedRightID = w.id
                                        store.selectedTab = 1
                                    } label: {
                                        rightWidgetPreviewPill(w, isSelected: isSel)
                                    }
                                    .buttonStyle(PremiumPressStyle(scale: 0.95))
                                }
                            }
                            .padding(.horizontal, 5)
                        }
                        .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34)
                        .background(
                            ZStack {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(store.barTheme.stripSwiftColor)
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(Color.white.opacity(store.barTheme.isLight ? 0.35 : 0.10), lineWidth: 0.7)
                            }
                        )
                        .opacity(max(0.28, store.touchBarBrightness))
                    }

                    // Recessed Touch ID sensor ring
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(LinearGradient(colors: [Color(white: 0.14), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
                        Circle()
                            .strokeBorder(
                                LinearGradient(colors: [Color.white.opacity(0.32), Color.white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: 1.2
                            )
                            .padding(6.5)
                    }
                    .frame(width: 32, height: 32)
                }
                .padding(.horizontal, 8).padding(.vertical, 7)
                .background(
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(LinearGradient(colors: [Color(white: 0.13), Color(white: 0.06)], startPoint: .top, endPoint: .bottom))
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(
                                LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom),
                                lineWidth: 0.85
                            )
                    }
                )
                .shadow(color: Color.black.opacity(0.28), radius: 10, x: 0, y: 4)
            }
        }
        .animation(.spring(response: 0.30, dampingFraction: 1.0), value: store.activeProfileIndex)
        .animation(.spring(response: 0.30, dampingFraction: 1.0), value: store.isPreviewingIdle)
    }

    @ViewBuilder
    private func rightWidgetPreviewPill(_ w: RightWidgetItem, isSelected: Bool) -> some View {
        let bg: Color = {
            if w.useCustomColor { return w.customColor.swiftColor }
            if w.kind == .mic { return Color(red: 0.24, green: 0.78, blue: 0.44) }
            if w.kind == .caffeine && store.caffeineActive { return Color(red: 1.0, green: 0.70, blue: 0.24) }
            if w.kind == .close { return store.barTheme.isLight ? Color(red: 0.86, green: 0.87, blue: 0.90) : Color(white: 0.25) }
            return store.barTheme.isLight ? Color.white.opacity(0.92) : Color(white: 0.22)
        }()
        let isLightBg: Bool = {
            if w.useCustomColor { return w.customColor.prefersDarkText }
            if w.kind == .mic { return false }
            if w.kind == .caffeine && store.caffeineActive { return true }
            return store.barTheme.isLight
        }()
        let fg: Color = isLightBg ? Color.black.opacity(0.88) : .white
        let previewText: String? = {
            switch w.kind {
            case .media: return w.iconOnly ? nil : "Música"
            case .cpu: return "14%"
            case .pomodoro: return store.formattedPomo()
            case .caffeine, .clipboard: return nil
            case .stopwatch: return store.formattedStopwatch()
            case .todo: return w.iconOnly ? nil : store.topActiveTodoTitle()
            case .weather: return store.weatherTemp
            case .battery: return w.iconOnly ? nil : "78%"
            case .clock: return store.clockFormat.formatted()
            case .mic, .volume, .brightness, .close: return nil
            case .autocorrect, .screenshot, .lock, .pinnedApp, .pinnedScript:
                return w.iconOnly ? nil : w.displayTitle
            }
        }()

        HStack(spacing: 3) {
            if let data = w.customIconData, let img = NSImage(data: data) {
                Image(nsImage: img).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                    .frame(width: 15, height: 15).clipShape(RoundedRectangle(cornerRadius: 3.5))
            } else if !((w.kind == .clock || w.kind == .weather) && w.iconOnly) {
                let sym = (w.kind == .weather && w.customSFSymbol.isEmpty) ? store.weatherSymbol : w.effectiveSymbol
                Image(systemName: sym).font(.system(size: 10.5, weight: .semibold))
            }
            if let t = previewText {
                Text(t).font(.system(size: 10, weight: .semibold, design: (w.kind == .clock || w.kind == .battery || w.kind == .cpu || w.kind == .pomodoro || w.kind == .stopwatch) ? .monospaced : .default))
                    .lineLimit(1)
            }
        }
        .foregroundStyle(fg)
        .frame(width: CGFloat(max(30, min(160, w.width))), height: 27)
        .background(StudioKeycapSurface(baseColor: bg, isLightColor: isLightBg, isSelected: isSelected))
    }
}

struct ContentView: View {
    @ObservedObject var store: TouchBarStore

    var preferredScheme: ColorScheme? {
        switch store.appAppearance {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }

    private let navTabs: [(Int, String, String)] = [
        (0, "Botones", "rectangle.compress.vertical"),
        (1, "Derecha", "sidebar.right"),
        (2, "Mini-Apps", "square.grid.2x2.fill"),
        (3, "Sistema", "sparkles")
    ]

    var body: some View {
        ZStack {
            // Subtle atmospheric studio canvas
            LinearGradient(
                colors: [
                    Color(nsColor: .windowBackgroundColor),
                    Color.accentColor.opacity(0.035),
                    Color(nsColor: .windowBackgroundColor)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 11) {
                // Integrated Glass Titlebar Chrome (respecting macOS traffic lights)
                HStack(spacing: 12) {
                    Spacer().frame(width: 62)

                    // Brand Mark
                    HStack(spacing: 9) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [Color(red: 0.22, green: 0.72, blue: 1.0), Color(red: 0.24, green: 0.42, blue: 0.98)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 30, height: 30)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.75)
                                )
                                .shadow(color: Color.blue.opacity(0.30), radius: 5, y: 2)
                            Image(systemName: "slider.horizontal.below.rectangle")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                        }

                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 5) {
                                Text("TouchBar Studio")
                                    .font(.system(size: 14, weight: .bold))
                                    .tracking(-0.3)
                                Text("v1.0")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 5).padding(.vertical, 1.5)
                                    .background(Color.accentColor.opacity(0.14), in: Capsule())
                                    .foregroundStyle(Color.accentColor)
                            }
                            Text("Control nativo de tu Touch Bar")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    // Custom Animated Glass Segmented Navigation
                    HStack(spacing: 3) {
                        ForEach(navTabs, id: \.0) { tag, title, sym in
                            let isSel = (store.selectedTab == tag)
                            Button {
                                store.selectedTab = tag
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: sym).font(.system(size: 11, weight: .semibold))
                                    Text(title).font(.system(size: 11.5, weight: isSel ? .semibold : .medium))
                                }
                                .padding(.horizontal, 11).padding(.vertical, 6)
                                .background {
                                    if isSel {
                                        Capsule()
                                            .fill(Color.accentColor)
                                            .shadow(color: Color.accentColor.opacity(0.32), radius: 5, y: 1.5)
                                    }
                                }
                                .foregroundStyle(isSel ? Color.white : Color.primary.opacity(0.78))
                                .contentShape(Capsule())
                            }
                            .buttonStyle(PremiumPressStyle(scale: 0.96))
                        }
                    }
                    .padding(3)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.7))
                    .animation(.spring(response: 0.28, dampingFraction: 1.0), value: store.selectedTab)

                    Spacer()

                    // Compact Appearance Cycle Button
                    Button {
                        let all = AppAppearanceMode.allCases
                        if let i = all.firstIndex(of: store.appAppearance) {
                            store.appAppearance = all[(i + 1) % all.count]
                            store.saveConfigImmediate()
                        }
                    } label: {
                        let icon = store.appAppearance == .light ? "sun.max.fill" : (store.appAppearance == .dark ? "moon.fill" : "circle.lefthalf.filled")
                        Image(systemName: icon)
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 28, height: 28)
                            .background(.regularMaterial, in: Circle())
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.7))
                    }
                    .buttonStyle(PremiumPressStyle())
                    .help("Apariencia de la ventana: \(store.appAppearance.rawValue)")

                    // Prominent Refresh Pill
                    Button {
                        store.isPreviewingIdle = false
                        store.liveBarEnabled = true
                        store.saveConfigImmediate()
                        store.syncLiveBar(forceRePresent: true)
                        let fmt = DateFormatter(); fmt.dateFormat = "HH:mm:ss"
                        store.statusMessage = "Barra reactivada y refrescada (\(fmt.string(from: Date())))"
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .bold))
                            Text("Refrescar").font(.system(size: 11.5, weight: .semibold))
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .foregroundStyle(.white)
                        .background(
                            LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.82)], startPoint: .top, endPoint: .bottom),
                            in: Capsule()
                        )
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.7))
                        .shadow(color: Color.accentColor.opacity(0.28), radius: 5, y: 2)
                    }
                    .buttonStyle(PremiumPressStyle())
                }
                .padding(.top, 2)

                LiveTouchBarPreviewBar(store: store)

                // Active Studio Workspace
                Group {
                    switch store.selectedTab {
                    case 0: ButtonsEditorView(store: store)
                    case 1: RightDockEditorView(store: store)
                    case 2: MiniAppsView(store: store)
                    default: IdleAndSystemView(store: store)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.spring(response: 0.28, dampingFraction: 1.0), value: store.selectedTab)

                // Minimalist Glass Status Footer
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.system(size: 11))
                    Text(store.statusMessage)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    if store.accessibilityGranted {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.shield.fill").font(.system(size: 10))
                            Text("Accesibilidad activa").font(.system(size: 10.5, weight: .semibold))
                        }
                        .foregroundStyle(.green)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.green.opacity(0.12), in: Capsule())
                    } else {
                        Button { store.openAccessibilitySettings() } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "hand.raised.fill").font(.system(size: 10))
                                Text("Activar Accesibilidad").font(.system(size: 10.5, weight: .semibold))
                            }
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Color.orange.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(PremiumPressStyle())
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.6))
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .preferredColorScheme(preferredScheme)
    }
}

struct ButtonsEditorView: View {
    @ObservedObject var store: TouchBarStore

    var selectedBinding: Binding<StudioButtonItem>? {
        guard store.profiles.indices.contains(store.activeProfileIndex),
              let id = store.selectedID,
              let idx = store.profiles[store.activeProfileIndex].buttons.firstIndex(where: { $0.id == id }) else { return nil }
        return $store.profiles[store.activeProfileIndex].buttons[idx]
    }

    var activeProfileBinding: Binding<TouchBarProfile>? {
        guard store.profiles.indices.contains(store.activeProfileIndex) else { return nil }
        return $store.profiles[store.activeProfileIndex]
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    if let prof = store.activeProfile {
                        let pCol = prof.resolvedPillColor(barTheme: store.barTheme)
                        Button {
                            store.isEditingProfile.toggle()
                        } label: {
                            HStack(spacing: 5) {
                                RoundedRectangle(cornerRadius: 5).fill(pCol.swiftColor)
                                    .frame(width: 22, height: 22)
                                    .overlay {
                                        if let data = prof.customIconData, let img = NSImage(data: data) {
                                            Image(nsImage: img).resizable().aspectRatio(contentMode: .fit).frame(width: 15, height: 15).clipShape(RoundedRectangle(cornerRadius: 3))
                                        } else {
                                            Image(systemName: prof.sfSymbol).font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(pCol.prefersDarkText ? .black : .white)
                                        }
                                    }
                                Text(prof.name).font(.caption.weight(.semibold)).lineLimit(1)
                                Spacer(minLength: 2)
                                Image(systemName: "paintbrush.fill").font(.system(size: 10)).foregroundStyle(store.isEditingProfile ? Color.accentColor : .secondary)
                            }
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(store.isEditingProfile ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(store.isEditingProfile ? Color.accentColor : Color.clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .help("Personalizar nombre, ícono, color y ancho de este perfil")
                    }
                    Menu {
                        if store.installedApps.contains("Claude") {
                            Button("Claude (44px)") { store.isEditingProfile = false; store.addAppButton(appName: "Claude", compact: true) }
                        }
                        if store.installedApps.contains("Antigravity") {
                            Button("Antigravity (44px)") { store.isEditingProfile = false; store.addAppButton(appName: "Antigravity", compact: true) }
                        }
                        Button { store.isEditingProfile = false; store.addAutocorrectButton() } label: { Label("Corregir texto (Ortografía)", systemImage: "textformat.abc.dottedunderline") }
                        Divider()
                        Button { store.isEditingProfile = false; store.addShortcut(kind: .app) } label: { Label("Aplicación", systemImage: "app.badge") }
                        Button { store.isEditingProfile = false; store.addShortcut(kind: .fileOrFolder) } label: { Label("Carpeta / Archivo", systemImage: "folder") }
                        Button { store.isEditingProfile = false; store.addShortcut(kind: .webURL) } label: { Label("Página Web", systemImage: "globe") }
                        Button { store.isEditingProfile = false; store.addShortcut(kind: .windowAction) } label: { Label("Gestión de Ventana", systemImage: "macwindow.on.rectangle") }
                        Button { store.isEditingProfile = false; store.addShortcut(kind: .hotkey) } label: { Label("Atajo de Teclado", systemImage: "keyboard") }
                        Button { store.isEditingProfile = false; store.addShortcut(kind: .macShortcut) } label: { Label("Atajo de macOS", systemImage: "bolt.fill") }
                        Button { store.isEditingProfile = false; store.addShortcut(kind: .customScript) } label: { Label("Script (zsh)", systemImage: "terminal") }
                    } label: {
                        Label("Nuevo", systemImage: "plus")
                    }
                    .menuStyle(.borderedButton).controlSize(.small)
                }

                List(selection: Binding(
                    get: { store.isEditingProfile ? nil : store.selectedID },
                    set: { newVal in
                        store.selectedID = newVal
                        if newVal != nil { store.isEditingProfile = false }
                    }
                )) {
                    ForEach(store.currentButtons) { item in
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 5).fill(item.color.swiftColor)
                                .frame(width: 24, height: 24).overlay(IconBadgeView(item: item, size: 16))
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 4) {
                                    Text(item.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                    Text("\(Int(item.width))px")
                                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                        .padding(.horizontal, 4).background(Color.accentColor.opacity(0.15), in: Capsule())
                                }
                                Text(item.iconOnly ? "Solo ícono" : item.kind.label)
                                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 2)
                        .tag(item.id)
                    }
                    .onMove { src, dst in store.moveButtons(from: src, to: dst) }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .clipShape(RoundedRectangle(cornerRadius: 8))

                HStack(spacing: 6) {
                    if let id = store.selectedID {
                        Button { store.moveButton(id: id, direction: -1) } label: { Image(systemName: "arrow.up") }.controlSize(.small)
                        Button { store.moveButton(id: id, direction: 1) } label: { Image(systemName: "arrow.down") }.controlSize(.small)
                        Button(role: .destructive) { store.deleteButton(id: id) } label: { Image(systemName: "trash") }.controlSize(.small)
                    }
                    Spacer()
                    if store.profiles.count > 1 {
                        Button(role: .destructive) { store.confirmDeleteActiveProfile() } label: { Text("Borrar perfil").font(.caption2) }
                            .controlSize(.small)
                    }
                }
            }
            .frame(width: 230)

            if store.isEditingProfile, let pBinding = activeProfileBinding {
                ProfileInspectorView(store: store, profile: pBinding)
            } else if let binding = selectedBinding {
                ScrollView {
                    VStack(alignment: .leading, spacing: 11) {
                        HStack(spacing: 8) {
                            TextField("Nombre", text: Binding(
                                get: { binding.title.wrappedValue },
                                set: { binding.title.wrappedValue = $0; store.syncLiveBar() }
                            )).textFieldStyle(.roundedBorder)

                            Toggle("Solo ícono", isOn: Binding(
                                get: { binding.iconOnly.wrappedValue },
                                set: { isCompact in
                                    binding.iconOnly.wrappedValue = isCompact
                                    if isCompact && binding.width.wrappedValue > 64 { binding.width.wrappedValue = 44 }
                                    else if !isCompact && binding.width.wrappedValue < 70 { binding.width.wrappedValue = 96 }
                                    store.syncLiveBar()
                                }
                            )).toggleStyle(.switch).controlSize(.small)

                            Toggle("Visible", isOn: Binding(
                                get: { binding.enabled.wrappedValue },
                                set: { binding.enabled.wrappedValue = $0; store.syncLiveBar() }
                            )).toggleStyle(.switch).controlSize(.small)

                            Button { store.executeButton(binding.wrappedValue) } label: { Label("Probar", systemImage: "play.fill") }
                                .buttonStyle(.bordered).controlSize(.small)
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("Ancho exacto en Touch Bar").font(.caption.weight(.semibold))
                                Spacer()
                                Text("\(Int(binding.width.wrappedValue)) px").font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(Color.accentColor)
                            }
                            HStack(spacing: 6) {
                                Slider(value: Binding(
                                    get: { binding.width.wrappedValue },
                                    set: { binding.width.wrappedValue = $0; store.syncLiveBar() }
                                ), in: 34...180, step: 2)
                                .id(binding.wrappedValue.id)
                                Button("44px") { binding.iconOnly.wrappedValue = true; binding.width.wrappedValue = 44; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                                Button("92px") { binding.iconOnly.wrappedValue = false; binding.width.wrappedValue = 92; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                                Button("136px") { binding.iconOnly.wrappedValue = false; binding.width.wrappedValue = 136; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                            }
                        }
                        .padding(9).background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Tipo de acción:").font(.caption.weight(.semibold))
                                Picker("", selection: Binding(
                                    get: { binding.kind.wrappedValue },
                                    set: { newKind in
                                        binding.kind.wrappedValue = newKind
                                        if newKind != .customScript {
                                            var copy = binding.wrappedValue; copy.rebuildScriptFromShortcut(); binding.wrappedValue = copy
                                        }
                                        store.syncLiveBar()
                                    }
                                )) {
                                    ForEach(ShortcutKind.allCases) { k in Text(k.label).tag(k) }
                                }
                                .labelsHidden().frame(maxWidth: 230)
                                Spacer()
                            }
                            ShortcutConfigEditor(store: store, binding: binding)
                        }
                        .padding(9).background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))

                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                StudioSectionLabel(text: "COLOR DE LA TECLA", symbol: "paintpalette.fill")
                                Spacer()
                                ColorPicker("Libre:", selection: Binding(
                                    get: { binding.color.wrappedValue.swiftColor },
                                    set: { binding.color.wrappedValue = RGBAColor.fromSwiftColor($0); store.syncLiveBar() }
                                ), supportsOpacity: false).controlSize(.small)
                            }
                            StudioColorSwatchGrid(selectedColor: binding.color.wrappedValue) { rgb in
                                binding.color.wrappedValue = rgb
                                store.syncLiveBar()
                            }
                        }

                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 6) {
                                StudioSectionLabel(text: "ÍCONO", symbol: "sparkles")
                                Spacer()
                                Button("App…") { store.pickAppIconOnly(for: binding.wrappedValue.id) }.buttonStyle(.bordered).controlSize(.small)
                                Button("Imagen…") { store.pickCustomImageIcon(for: binding.wrappedValue.id) }.buttonStyle(.bordered).controlSize(.small)
                                if binding.customIconBase64.wrappedValue != nil {
                                    Button("Símbolo") { binding.customIconBase64.wrappedValue = nil; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                                }
                            }
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 6) {
                                ForEach(IconHelper.sfChoices, id: \.0) { sym, label in
                                    let isSel = (binding.customIconBase64.wrappedValue == nil && binding.sfSymbol.wrappedValue == sym)
                                    Button {
                                        binding.customIconBase64.wrappedValue = nil; binding.sfSymbol.wrappedValue = sym; store.syncLiveBar()
                                    } label: {
                                        Image(systemName: sym)
                                            .font(.system(size: 13.5, weight: isSel ? .semibold : .regular))
                                            .foregroundStyle(isSel ? Color.accentColor : Color.primary)
                                            .frame(maxWidth: .infinity, minHeight: 28)
                                            .background(isSel ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(isSel ? Color.accentColor : Color.clear, lineWidth: 1.5))
                                    }
                                    .buttonStyle(PremiumPressStyle(scale: 0.93))
                                    .help(label)
                                }
                            }
                        }
                    }
                    .padding(13)
                }
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.26), Color.black.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
                )
                .shadow(color: Color.black.opacity(0.06), radius: 8, y: 3)
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "plus.circle").font(.title).foregroundStyle(.secondary)
                    Text("Pulsa «Nuevo» para agregar un botón a este perfil").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.top, 6)
    }
}

struct ProfileInspectorView: View {
    @ObservedObject var store: TouchBarStore
    @Binding var profile: TouchBarProfile

    private let profileSymbols: [(String, String)] = [
        ("sparkles", "Principal"), ("video.fill", "Reuniones"), ("macwindow.on.rectangle", "Ventanas"), ("briefcase.fill", "Trabajo"),
        ("laptopcomputer", "Dev"), ("gamecontroller.fill", "Juegos"), ("music.note", "Música"), ("paintbrush.fill", "Diseño"),
        ("hammer.fill", "Herramientas"), ("terminal.fill", "Terminal"), ("book.fill", "Lectura"), ("graduationcap.fill", "Estudio"),
        ("house.fill", "Inicio"), ("bolt.fill", "Rápido"), ("star.fill", "Favorito"), ("flame.fill", "Foco"),
        ("heart.fill", "Personal"), ("globe", "Web"), ("brain.head.profile", "IA"), ("waveform", "Audio"),
        ("camera.fill", "Media"), ("folder.fill", "Archivos"), ("gearshape.fill", "Sistema"), ("square.stack.3d.up", "Perfil")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 8) {
                    Text("Perfil:").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    TextField("Nombre del perfil", text: Binding(
                        get: { profile.name },
                        set: { profile.name = $0; store.syncLiveBar() }
                    )).textFieldStyle(.roundedBorder)

                    Toggle("Solo ícono", isOn: Binding(
                        get: { profile.effectiveIconOnly },
                        set: { compact in
                            profile.iconOnly = compact
                            if compact && profile.effectiveWidth > 54 { profile.width = 40 }
                            else if !compact && profile.effectiveWidth < 68 { profile.width = 86 }
                            store.syncLiveBar()
                        }
                    )).toggleStyle(.switch).controlSize(.small)

                    Toggle("Mostrar", isOn: Binding(
                        get: { store.showProfileSwitcher },
                        set: { store.showProfileSwitcher = $0; store.syncLiveBar(forceRePresent: true) }
                    )).toggleStyle(.switch).controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("Ancho del botón de perfil en Touch Bar").font(.caption.weight(.semibold))
                        Spacer()
                        Text("\(Int(profile.effectiveWidth)) px").font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(Color.accentColor)
                    }
                    HStack(spacing: 6) {
                        Slider(value: Binding(
                            get: { profile.effectiveWidth },
                            set: { profile.width = $0; store.syncLiveBar() }
                        ), in: 34...160, step: 2)
                        .id(profile.id)
                        Button("40px") { profile.iconOnly = true; profile.width = 40; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                        Button("86px") { profile.iconOnly = false; profile.width = 86; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                        Button("116px") { profile.iconOnly = false; profile.width = 116; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                    }
                }
                .padding(9).background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Toggle("Color personalizado del perfil", isOn: Binding(
                            get: { profile.effectiveUseCustomColor },
                            set: { enabled in
                                profile.useCustomColor = enabled
                                if enabled && profile.color == nil { profile.color = RGBAColor(r: 0.39, g: 0.76, b: 1.0) }
                                store.syncLiveBar()
                            }
                        )).toggleStyle(.switch).controlSize(.small).font(.caption.weight(.semibold))
                        Spacer()
                        if profile.effectiveUseCustomColor {
                            ColorPicker("Libre:", selection: Binding(
                                get: { profile.effectiveColor.swiftColor },
                                set: { profile.color = RGBAColor.fromSwiftColor($0); store.syncLiveBar() }
                            ), supportsOpacity: false).controlSize(.small)
                        } else {
                            Text("Usa el color del tema").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    if profile.effectiveUseCustomColor {
                        StudioColorSwatchGrid(selectedColor: profile.effectiveColor) { rgb in
                            profile.color = rgb
                            store.syncLiveBar()
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        StudioSectionLabel(text: "ÍCONO DEL PERFIL", symbol: "sparkles")
                        Spacer()
                        Button("App…") { store.pickProfileAppIcon() }.buttonStyle(.bordered).controlSize(.small)
                        Button("Imagen…") { store.pickProfileImageIcon() }.buttonStyle(.bordered).controlSize(.small)
                        if profile.customIconBase64 != nil {
                            Button("Símbolo") { profile.customIconBase64 = nil; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                        }
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 6) {
                        ForEach(profileSymbols, id: \.0) { sym, label in
                            let isSel = (profile.customIconBase64 == nil && profile.sfSymbol == sym)
                            Button {
                                profile.customIconBase64 = nil
                                profile.sfSymbol = sym
                                store.syncLiveBar()
                            } label: {
                                Image(systemName: sym)
                                    .font(.system(size: 13.5, weight: isSel ? .semibold : .regular))
                                    .foregroundStyle(isSel ? Color.accentColor : Color.primary)
                                    .frame(maxWidth: .infinity, minHeight: 28)
                                    .background(isSel ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(isSel ? Color.accentColor : Color.clear, lineWidth: 1.5))
                            }
                            .buttonStyle(PremiumPressStyle(scale: 0.93))
                            .help(label)
                        }
                    }
                }

                HStack(spacing: 8) {
                    Button { store.moveActiveProfile(direction: -1) } label: { Label("Mover izq.", systemImage: "arrow.left") }
                        .buttonStyle(.bordered).controlSize(.small)
                        .disabled(store.activeProfileIndex <= 0)
                    Button { store.moveActiveProfile(direction: 1) } label: { Label("Mover der.", systemImage: "arrow.right") }
                        .buttonStyle(.bordered).controlSize(.small)
                        .disabled(store.activeProfileIndex >= store.profiles.count - 1)
                    Button { store.duplicateActiveProfile() } label: { Label("Duplicar", systemImage: "plus.square.on.square") }
                        .buttonStyle(.bordered).controlSize(.small)
                    Spacer()
                    if store.profiles.count > 1 {
                        Button(role: .destructive) { store.confirmDeleteActiveProfile() } label: { Label("Borrar perfil", systemImage: "trash") }
                            .buttonStyle(.bordered).controlSize(.small)
                    }
                }
                .padding(.top, 2)
            }
                .padding(13)
            }
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.26), Color.black.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
            )
            .shadow(color: Color.black.opacity(0.06), radius: 8, y: 3)
    }
}

struct ShortcutConfigEditor: View {
    @ObservedObject var store: TouchBarStore
    @Binding var binding: StudioButtonItem

    var body: some View {
        switch binding.kind {
        case .app:
            HStack(spacing: 8) {
                Picker("", selection: Binding(
                    get: { binding.targetValue },
                    set: { val in
                        binding.targetValue = val; binding.title = val
                        if let png = IconHelper.appIconPNG(appNameOrPath: val) { binding.customIconData = png }
                        binding.rebuildScriptFromShortcut(); store.syncLiveBar()
                    }
                )) {
                    if !store.installedApps.contains(binding.targetValue) && !binding.targetValue.isEmpty { Text(binding.targetValue).tag(binding.targetValue) }
                    ForEach(store.installedApps, id: \.self) { app in Text(app).tag(app) }
                }.labelsHidden()
                Button("Elegir…") { store.pickFileOrApp(for: binding.id, appsOnly: true) }.buttonStyle(.bordered).controlSize(.small)
            }
        case .fileOrFolder:
            HStack(spacing: 8) {
                TextField("Ruta", text: Binding(get: { binding.targetValue }, set: { binding.targetValue = $0; binding.rebuildScriptFromShortcut(); store.scheduleSave() })).textFieldStyle(.roundedBorder)
                Button("Elegir…") { store.pickFileOrApp(for: binding.id, appsOnly: false) }.buttonStyle(.bordered).controlSize(.small)
            }
        case .webURL:
            HStack(spacing: 6) {
                TextField("https://...", text: Binding(get: { binding.targetValue }, set: { binding.targetValue = $0; binding.rebuildScriptFromShortcut(); store.scheduleSave() })).textFieldStyle(.roundedBorder)
                ForEach([("YouTube", "https://youtube.com"), ("Gmail", "https://mail.google.com"), ("GitHub", "https://github.com")], id: \.0) { lbl, u in
                    Button(lbl) { binding.targetValue = u; binding.title = lbl; binding.rebuildScriptFromShortcut(); store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                }
            }
        case .windowAction:
            Picker("", selection: Binding(
                get: { WindowSnapAction(rawValue: binding.targetValue) ?? .leftHalf },
                set: { snap in
                    binding.targetValue = snap.rawValue; binding.title = snap.label; binding.sfSymbol = snap.sfSymbol
                    binding.customIconBase64 = nil; binding.rebuildScriptFromShortcut(); store.syncLiveBar()
                }
            )) {
                ForEach(WindowSnapAction.allCases) { s in Label(s.label, systemImage: s.sfSymbol).tag(s) }
            }.labelsHidden()
        case .hotkey:
            HStack(spacing: 8) {
                Toggle("⌘", isOn: Binding(get: { binding.hotkeyCmd }, set: { binding.hotkeyCmd = $0; binding.rebuildScriptFromShortcut(); store.scheduleSave() }))
                Toggle("⇧", isOn: Binding(get: { binding.hotkeyShift }, set: { binding.hotkeyShift = $0; binding.rebuildScriptFromShortcut(); store.scheduleSave() }))
                Toggle("⌥", isOn: Binding(get: { binding.hotkeyOpt }, set: { binding.hotkeyOpt = $0; binding.rebuildScriptFromShortcut(); store.scheduleSave() }))
                Toggle("⌃", isOn: Binding(get: { binding.hotkeyCtrl }, set: { binding.hotkeyCtrl = $0; binding.rebuildScriptFromShortcut(); store.scheduleSave() }))
                TextField("Tecla", text: Binding(get: { binding.hotkeyKey }, set: { binding.hotkeyKey = $0; binding.rebuildScriptFromShortcut(); store.scheduleSave() })).textFieldStyle(.roundedBorder).frame(width: 72)
            }
        case .macShortcut:
            Picker("", selection: Binding(
                get: { binding.targetValue },
                set: { val in binding.targetValue = val; binding.title = val; binding.rebuildScriptFromShortcut(); store.syncLiveBar() }
            )) {
                ForEach(store.macShortcuts, id: \.self) { sc in Text(sc).tag(sc) }
            }.labelsHidden()
        case .customScript:
            TextEditor(text: Binding(get: { binding.script }, set: { binding.script = $0; store.scheduleSave() }))
                .font(.system(size: 11, design: .monospaced)).frame(height: 68).padding(4)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
        }
    }
}

struct RightDockEditorView: View {
    @ObservedObject var store: TouchBarStore

    var selectedBinding: Binding<RightWidgetItem>? {
        guard let id = store.selectedRightID,
              let idx = store.rightWidgets.firstIndex(where: { $0.id == id }) else { return nil }
        return $store.rightWidgets[idx]
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Fijos (Derecha)").font(.caption.weight(.semibold))
                    Spacer()
                    Menu {
                        Section("Acciones fijas (en todos los perfiles)") {
                            Button { store.addRightWidget(kind: .autocorrect) } label: { Label("Corregir texto (Ortografía)", systemImage: "textformat.abc.dottedunderline") }
                            Button { store.addRightWidget(kind: .screenshot) } label: { Label("Captura de pantalla", systemImage: "camera.fill") }
                            Button { store.addRightWidget(kind: .lock) } label: { Label("Bloquear pantalla", systemImage: "lock.fill") }
                            Button { store.addRightWidget(kind: .pinnedApp) } label: { Label("App fija…", systemImage: "app.badge") }
                            Button { store.addRightWidget(kind: .pinnedScript) } label: { Label("Script fijo (zsh)", systemImage: "terminal.fill") }
                        }
                        Divider()
                        Section("Mini-Apps integradas") {
                            Button { store.addRightWidget(kind: .pomodoro) } label: { Label("Pomodoro Pro", systemImage: "timer") }
                            Button { store.addRightWidget(kind: .caffeine) } label: { Label("Cafeína (Mantener despierto)", systemImage: "cup.and.saucer.fill") }
                            Button { store.addRightWidget(kind: .stopwatch) } label: { Label("Cronómetro", systemImage: "stopwatch") }
                            Button { store.addRightWidget(kind: .clipboard) } label: { Label("Portapapeles (selector)", systemImage: "doc.on.clipboard") }
                            Button { store.addRightWidget(kind: .todo) } label: { Label("Mini Tareas", systemImage: "checklist") }
                            Button { store.addRightWidget(kind: .weather) } label: { Label("Clima en vivo", systemImage: "cloud.sun.fill") }
                        }
                        Divider()
                        Section("Controles del sistema") {
                            Button { store.addRightWidget(kind: .mic) } label: { Label("Micrófono en vivo", systemImage: "mic.fill") }
                            Button { store.addRightWidget(kind: .volume) } label: { Label("Volumen (deslizador)", systemImage: "speaker.wave.2") }
                            Button { store.addRightWidget(kind: .brightness) } label: { Label("Brillo (Pantalla/Barra/Teclado)", systemImage: "sun.max") }
                            Button { store.addRightWidget(kind: .battery) } label: { Label("Batería %", systemImage: "battery.75percent") }
                            Button { store.addRightWidget(kind: .clock) } label: { Label("Reloj", systemImage: "clock") }
                            Button { store.addRightWidget(kind: .media) } label: { Label("Música en reproducción", systemImage: "music.note") }
                            Button { store.addRightWidget(kind: .cpu) } label: { Label("Monitor CPU %", systemImage: "cpu") }
                            Button { store.addRightWidget(kind: .close) } label: { Label("Ocultar barra (✕)", systemImage: "xmark") }
                        }
                    } label: {
                        Label("Agregar", systemImage: "plus")
                    }
                    .menuStyle(.borderedButton).controlSize(.small)
                }

                List(selection: $store.selectedRightID) {
                    ForEach(store.rightWidgets) { item in
                        HStack(spacing: 8) {
                            let badgeBg: Color = item.useCustomColor
                                ? item.customColor.swiftColor
                                : (item.kind == .mic ? Color(red: 0.24, green: 0.78, blue: 0.44) : Color.secondary.opacity(0.18))
                            let badgeFg: Color = item.useCustomColor
                                ? (item.customColor.prefersDarkText ? .black : .white)
                                : (item.kind == .mic ? .white : .primary)

                            RoundedRectangle(cornerRadius: 5).fill(badgeBg)
                                .frame(width: 24, height: 24)
                                .overlay {
                                    if let data = item.customIconData, let img = NSImage(data: data) {
                                        Image(nsImage: img).resizable().aspectRatio(contentMode: .fit).frame(width: 16, height: 16).clipShape(RoundedRectangle(cornerRadius: 3))
                                    } else {
                                        Image(systemName: item.effectiveSymbol).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(badgeFg)
                                    }
                                }
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 4) {
                                    Text(item.displayTitle).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                    Text("\(Int(item.width))px")
                                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                        .padding(.horizontal, 4).background(Color.accentColor.opacity(0.15), in: Capsule())
                                }
                                Text(item.enabled ? (item.useCustomColor ? "Color propio" : "Color del tema") : "Oculto")
                                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if !item.enabled {
                                Image(systemName: "eye.slash").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .opacity(item.enabled ? 1.0 : 0.48)
                        .padding(.vertical, 2)
                        .tag(item.id)
                    }
                    .onMove { src, dst in store.moveRightWidgets(from: src, to: dst) }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .clipShape(RoundedRectangle(cornerRadius: 8))

                HStack(spacing: 6) {
                    if let id = store.selectedRightID {
                        Button { store.moveRightWidget(id: id, direction: -1) } label: { Image(systemName: "arrow.up") }.controlSize(.small)
                        Button { store.moveRightWidget(id: id, direction: 1) } label: { Image(systemName: "arrow.down") }.controlSize(.small)
                        Button(role: .destructive) { store.deleteRightWidget(id: id) } label: { Image(systemName: "trash") }.controlSize(.small)
                    }
                    Spacer()
                    Button("Restaurar") { store.resetRightWidgetsDefault() }.font(.caption2).controlSize(.small)
                }
            }
            .frame(width: 235)

            if let binding = selectedBinding {
                ScrollView {
                    VStack(alignment: .leading, spacing: 11) {
                        HStack(spacing: 8) {
                            if binding.wrappedValue.kind.supportsCustomTitle {
                                TextField("Nombre", text: Binding(
                                    get: { binding.customTitle.wrappedValue.isEmpty ? binding.wrappedValue.displayTitle : binding.customTitle.wrappedValue },
                                    set: { binding.customTitle.wrappedValue = $0; store.syncLiveBar() }
                                )).textFieldStyle(.roundedBorder)
                            } else {
                                Label(binding.wrappedValue.displayTitle, systemImage: binding.wrappedValue.effectiveSymbol)
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                            }

                            Toggle("Visible", isOn: Binding(
                                get: { binding.enabled.wrappedValue },
                                set: { binding.enabled.wrappedValue = $0; store.syncLiveBar() }
                            )).toggleStyle(.switch).controlSize(.small)

                            Button {
                                LiveTouchBarEngine.shared.handleRightWidgetTap(binding.wrappedValue, store: store)
                            } label: {
                                Label("Probar", systemImage: "play.fill")
                            }
                            .buttonStyle(.bordered).controlSize(.small)
                        }

                        if binding.wrappedValue.kind.supportsCompactToggle {
                            Toggle(binding.wrappedValue.kind.compactToggleLabel, isOn: Binding(
                                get: { binding.iconOnly.wrappedValue },
                                set: { compact in
                                    binding.iconOnly.wrappedValue = compact
                                    if compact && binding.width.wrappedValue > 54 {
                                        binding.width.wrappedValue = (binding.wrappedValue.kind == .clock ? 46 : 38)
                                    } else if !compact && binding.width.wrappedValue < 60 {
                                        binding.width.wrappedValue = max(64, binding.wrappedValue.kind.defaultWidth)
                                    }
                                    store.syncLiveBar()
                                }
                            ))
                            .toggleStyle(.switch).controlSize(.small).font(.caption)
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("Ancho exacto en Touch Bar").font(.caption.weight(.semibold))
                                Spacer()
                                Text("\(Int(binding.width.wrappedValue)) px").font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(Color.accentColor)
                            }
                            HStack(spacing: 6) {
                                Slider(value: Binding(
                                    get: { binding.width.wrappedValue },
                                    set: { binding.width.wrappedValue = $0; store.syncLiveBar() }
                                ), in: 30...160, step: 2)
                                .id(binding.wrappedValue.id)
                                Button("36px") { binding.width.wrappedValue = 36; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                                Button("64px") { binding.width.wrappedValue = 64; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                                Button("92px") { binding.width.wrappedValue = 92; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                            }
                        }
                        .padding(9).background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

                        if binding.wrappedValue.kind == .clock {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Formato de hora").font(.caption.weight(.semibold))
                                Picker("", selection: Binding(
                                    get: { store.clockFormat },
                                    set: { newFmt in
                                        store.clockFormat = newFmt
                                        let minNeeded = binding.iconOnly.wrappedValue ? max(46, newFmt.recommendedWidth - 16) : newFmt.recommendedWidth
                                        if binding.width.wrappedValue < minNeeded {
                                            binding.width.wrappedValue = minNeeded
                                        }
                                        store.syncLiveBar()
                                    }
                                )) {
                                    ForEach(ClockFormatOption.allCases) { f in Text(f.rawValue).tag(f) }
                                }.labelsHidden()
                            }
                            .padding(9).background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                        }

                        if binding.wrappedValue.kind == .pinnedApp {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Aplicación fija").font(.caption.weight(.semibold))
                                HStack(spacing: 8) {
                                    Picker("", selection: Binding(
                                        get: { binding.targetValue.wrappedValue },
                                        set: { val in
                                            binding.targetValue.wrappedValue = val
                                            binding.customTitle.wrappedValue = val
                                            if let png = IconHelper.appIconPNG(appNameOrPath: val) { binding.customIconData.wrappedValue = png }
                                            store.syncLiveBar()
                                        }
                                    )) {
                                        ForEach(store.installedApps, id: \.self) { app in Text(app).tag(app) }
                                    }.labelsHidden()
                                    Button("Elegir…") { store.pickAppForRightWidget(id: binding.wrappedValue.id) }.buttonStyle(.bordered).controlSize(.small)
                                }
                            }
                            .padding(9).background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                        }

                        if binding.wrappedValue.kind == .pinnedScript {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Script (zsh)").font(.caption.weight(.semibold))
                                TextEditor(text: Binding(get: { binding.script.wrappedValue }, set: { binding.script.wrappedValue = $0; store.scheduleSave() }))
                                    .font(.system(size: 11, design: .monospaced)).frame(height: 62).padding(4)
                                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                            }
                            .padding(9).background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Toggle("Color personalizado", isOn: Binding(
                                    get: { binding.useCustomColor.wrappedValue },
                                    set: { binding.useCustomColor.wrappedValue = $0; store.syncLiveBar() }
                                )).toggleStyle(.switch).controlSize(.small).font(.caption.weight(.semibold))
                                Spacer()
                                if binding.useCustomColor.wrappedValue {
                                    ColorPicker("Libre:", selection: Binding(
                                        get: { binding.customColor.wrappedValue.swiftColor },
                                        set: { binding.customColor.wrappedValue = RGBAColor.fromSwiftColor($0); store.syncLiveBar() }
                                    ), supportsOpacity: false).controlSize(.small)
                                } else {
                                    Text("Sigue el tema de la barra").font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            if binding.useCustomColor.wrappedValue {
                                StudioColorSwatchGrid(selectedColor: binding.customColor.wrappedValue) { rgb in
                                    binding.customColor.wrappedValue = rgb
                                    store.syncLiveBar()
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 6) {
                                StudioSectionLabel(text: "ÍCONO PERSONALIZADO", symbol: "sparkles")
                                Spacer()
                                if binding.wrappedValue.kind == .pinnedApp || binding.wrappedValue.kind == .pinnedScript {
                                    Button("Imagen…") { store.pickImageIconForRightWidget(id: binding.wrappedValue.id) }.buttonStyle(.bordered).controlSize(.small)
                                }
                                if !binding.customSFSymbol.wrappedValue.isEmpty || binding.customIconBase64.wrappedValue != nil {
                                    Button("Por defecto") {
                                        binding.customSFSymbol.wrappedValue = ""
                                        binding.customIconBase64.wrappedValue = nil
                                        store.syncLiveBar()
                                    }.buttonStyle(.bordered).controlSize(.small)
                                }
                            }
                            let rightSymbols: [(String, String)] = [
                                ("mic.fill", "Mic"), ("speaker.wave.2", "Volumen"), ("sun.max", "Brillo"), ("clock", "Reloj"),
                                ("battery.75percent", "Batería"), ("music.note", "Música"), ("cpu", "CPU"), ("timer", "Pomodoro"),
                                ("textformat.abc.dottedunderline", "Corregir"), ("camera.fill", "Captura"), ("lock.fill", "Bloquear"), ("xmark", "Cerrar"),
                                ("sparkles", "Brillo IA"), ("bolt.fill", "Rápido"), ("gearshape", "Ajustes"), ("star.fill", "Favorito")
                            ]
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 6) {
                                ForEach(rightSymbols, id: \.0) { sym, label in
                                    let isSel = (binding.customIconBase64.wrappedValue == nil && binding.wrappedValue.effectiveSymbol == sym)
                                    Button {
                                        binding.customIconBase64.wrappedValue = nil
                                        binding.customSFSymbol.wrappedValue = sym
                                        store.syncLiveBar()
                                    } label: {
                                        Image(systemName: sym)
                                            .font(.system(size: 13.5, weight: isSel ? .semibold : .regular))
                                            .foregroundStyle(isSel ? Color.accentColor : Color.primary)
                                            .frame(maxWidth: .infinity, minHeight: 28)
                                            .background(isSel ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(isSel ? Color.accentColor : Color.clear, lineWidth: 1.5))
                                    }
                                    .buttonStyle(PremiumPressStyle(scale: 0.93))
                                    .help(label)
                                }
                            }
                        }
                    }
                    .padding(13)
                }
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.26), Color.black.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
                )
                .shadow(color: Color.black.opacity(0.06), radius: 8, y: 3)
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "sidebar.right").font(.title).foregroundStyle(.secondary)
                    Text("Selecciona un elemento de la barra derecha para personalizarlo").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.top, 6)
    }
}

struct MiniAppsView: View {
    @ObservedObject var store: TouchBarStore

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], alignment: .leading, spacing: 10) {
                // 1. Pomodoro Pro
                miniAppCard(title: "Pomodoro Pro", symbol: "timer", tint: .red, kind: .pomodoro) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(store.formattedPomo())
                                .font(.system(size: 24, weight: .bold, design: .monospaced))
                                .foregroundStyle(store.pomoRunning ? (store.pomoIsBreak ? .green : .red) : .primary)
                            Text(store.pomoIsBreak ? "Descanso" : "Enfoque")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background((store.pomoIsBreak ? Color.green : Color.red).opacity(0.15), in: Capsule())
                            Spacer()
                            Text("Hoy: \(store.miniApps.pomoCompletedToday)")
                                .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        }

                        HStack(spacing: 6) {
                            Button { store.pomoToggleStartPause() } label: {
                                Label(store.pomoRunning ? "Pausar" : "Iniciar", systemImage: store.pomoRunning ? "pause.fill" : "play.fill")
                            }.buttonStyle(.borderedProminent).tint(store.pomoIsBreak ? .green : .red).controlSize(.small)
                            Button("Reiniciar") { store.pomoReset() }.buttonStyle(.bordered).controlSize(.small)
                            Button(store.pomoIsBreak ? "Ir a Foco" : "Ir a Descanso") { store.pomoSwitchPhase() }.buttonStyle(.bordered).controlSize(.small)
                        }

                        HStack(spacing: 8) {
                            Picker("Trabajo:", selection: Binding(
                                get: { store.miniApps.pomoWorkMinutes },
                                set: { store.miniApps.pomoWorkMinutes = $0; if !store.pomoRunning && !store.pomoIsBreak { store.pomoSecondsLeft = $0 * 60 }; store.scheduleSave(); LiveTouchBarEngine.shared.refreshWidgetsUI(store: store) }
                            )) {
                                ForEach([15, 20, 25, 30, 45, 50], id: \.self) { m in Text("\(m)m").tag(m) }
                            }.controlSize(.small)

                            Picker("Descanso:", selection: Binding(
                                get: { store.miniApps.pomoBreakMinutes },
                                set: { store.miniApps.pomoBreakMinutes = $0; if !store.pomoRunning && store.pomoIsBreak { store.pomoSecondsLeft = $0 * 60 }; store.scheduleSave(); LiveTouchBarEngine.shared.refreshWidgetsUI(store: store) }
                            )) {
                                ForEach([3, 5, 10, 15], id: \.self) { m in Text("\(m)m").tag(m) }
                            }.controlSize(.small)
                        }

                        HStack(spacing: 6) {
                            Picker("Alarma:", selection: Binding(
                                get: { store.miniApps.pomoSoundName },
                                set: { store.miniApps.pomoSoundName = $0; store.scheduleSave() }
                            )) {
                                ForEach(MiniAppsConfig.soundChoices, id: \.self) { s in Text(s).tag(s) }
                            }.controlSize(.small)
                            Button { store.playSystemSound(store.miniApps.pomoSoundName) } label: {
                                Image(systemName: "speaker.wave.2.fill")
                            }.buttonStyle(.bordered).controlSize(.small).help("Probar sonido")
                            Toggle("Auto", isOn: Binding(
                                get: { store.miniApps.pomoAutoBreak },
                                set: { store.miniApps.pomoAutoBreak = $0; store.scheduleSave() }
                            )).toggleStyle(.checkbox).font(.caption2).help("Cambiar automáticamente a descanso al terminar")
                        }
                    }
                }

                // 2. Cafeína (Mantener Mac despierto)
                miniAppCard(title: "Cafeína (Despierto)", symbol: "cup.and.saucer.fill", tint: .orange, kind: .caffeine) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Circle().fill(store.caffeineActive ? Color.orange : Color.secondary.opacity(0.35)).frame(width: 9, height: 9)
                            Text(store.formattedCaffeineRemaining())
                                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            Spacer()
                            Button { store.toggleCaffeine() } label: {
                                Text(store.caffeineActive ? "Desactivar" : "Activar ☕")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(store.caffeineActive ? .orange : .accentColor)
                            .controlSize(.small)
                        }

                        Picker("Duración:", selection: Binding(
                            get: { store.miniApps.caffeineDurationMinutes },
                            set: { store.miniApps.caffeineDurationMinutes = $0; store.scheduleSave() }
                        )) {
                            Text("Sin límite").tag(0)
                            Text("30 min").tag(30)
                            Text("1 hora").tag(60)
                            Text("2 horas").tag(120)
                            Text("4 horas").tag(240)
                        }
                        .controlSize(.small)

                        Text("Evita que tu Mac apague pantalla o entre en reposo usando caffeinate nativo. Al tocar ☕ en la Touch Bar se alterna en 1 toque.")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }

                // 3. Cronómetro en vivo
                miniAppCard(title: "Cronómetro", symbol: "stopwatch", tint: .blue, kind: .stopwatch) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(store.formattedStopwatch())
                                .font(.system(size: 24, weight: .bold, design: .monospaced))
                                .foregroundStyle(store.stopwatchRunning ? .blue : .primary)
                            Spacer()
                            Button { store.stopwatchToggle() } label: {
                                Label(store.stopwatchRunning ? "Pausar" : "Iniciar", systemImage: store.stopwatchRunning ? "pause.fill" : "play.fill")
                            }.buttonStyle(.borderedProminent).tint(.blue).controlSize(.small)
                            Button("Vuelta") { store.stopwatchLap() }.buttonStyle(.bordered).controlSize(.small).disabled(store.stopwatchSeconds == 0)
                            Button("0") { store.stopwatchReset() }.buttonStyle(.bordered).controlSize(.small)
                        }
                        if store.stopwatchLaps.isEmpty {
                            Text("Mide tareas o reuniones. 1 toque en la Touch Bar inicia o pausa el cronómetro.")
                                .font(.caption2).foregroundStyle(.secondary)
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 2) {
                                    ForEach(store.stopwatchLaps, id: \.self) { lap in
                                        Text(lap).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                                    }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.frame(height: 52)
                        }
                    }
                }

                // 4. Clima en vivo
                miniAppCard(title: "Clima en vivo", symbol: store.weatherSymbol, tint: .cyan, kind: .weather) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: store.weatherSymbol).font(.title2).foregroundStyle(.cyan)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(store.weatherTemp)  ·  \(store.weatherLocation.isEmpty ? "Automático" : store.weatherLocation)")
                                    .font(.system(size: 13, weight: .bold))
                                Text(store.weatherCondition).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Button { store.refreshWeather(notifyStatus: true) } label: {
                                Image(systemName: "arrow.clockwise")
                            }.buttonStyle(.bordered).controlSize(.small)
                        }

                        HStack(spacing: 6) {
                            TextField("Ciudad (vacío = ubicación auto)", text: Binding(
                                get: { store.miniApps.weatherCity },
                                set: { store.miniApps.weatherCity = $0; store.scheduleSave() }
                            ))
                            .textFieldStyle(.roundedBorder).font(.caption)
                            .onSubmit { store.refreshWeather(notifyStatus: true) }

                            Toggle("°F", isOn: Binding(
                                get: { store.miniApps.weatherUseFahrenheit },
                                set: { store.miniApps.weatherUseFahrenheit = $0; store.scheduleSave(); store.refreshWeather() }
                            )).toggleStyle(.switch).controlSize(.small).font(.caption2)
                        }
                    }
                }

                // 5. Mini Tareas
                miniAppCard(title: "Mini Tareas", symbol: "checklist", tint: .green, kind: .todo) {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            TextField("Nueva tarea prioritaria…", text: $store.newTodoText)
                                .textFieldStyle(.roundedBorder).font(.caption)
                                .onSubmit { store.addTodo() }
                            Button("Agregar") { store.addTodo() }.buttonStyle(.borderedProminent).tint(.green).controlSize(.small)
                        }

                        if store.miniApps.todos.isEmpty {
                            Text("Agrega tareas aquí: verás tu pendiente principal en la Touch Bar y podrás tacharlas con 1 toque.")
                                .font(.caption2).foregroundStyle(.secondary)
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(store.miniApps.todos) { t in
                                        HStack(spacing: 6) {
                                            Button { store.toggleTodo(id: t.id) } label: {
                                                Image(systemName: t.done ? "checkmark.circle.fill" : "circle")
                                                    .foregroundStyle(t.done ? .green : .secondary)
                                            }.buttonStyle(.plain)
                                            Text(t.title).font(.caption).strikethrough(t.done).foregroundStyle(t.done ? .secondary : .primary).lineLimit(1)
                                            Spacer()
                                            Button { store.deleteTodo(id: t.id) } label: {
                                                Image(systemName: "xmark").font(.caption2).foregroundStyle(.secondary)
                                            }.buttonStyle(.plain)
                                        }
                                    }
                                }
                            }.frame(height: 82)
                            if store.miniApps.todos.contains(where: { $0.done }) {
                                Button("Limpiar completadas") { store.clearCompletedTodos() }.font(.caption2).buttonStyle(.link)
                            }
                        }
                    }
                }

                // 6. Historial del Portapapeles
                miniAppCard(title: "Portapapeles", symbol: "doc.on.clipboard", tint: .purple, kind: .clipboard) {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Toggle("Guardar copias", isOn: Binding(
                                get: { store.miniApps.clipboardHistoryEnabled },
                                set: { store.miniApps.clipboardHistoryEnabled = $0; store.scheduleSave() }
                            )).toggleStyle(.switch).controlSize(.small).font(.caption2)
                            Spacer()
                            Button("Limpiar") { store.clearClipboardHistory() }
                                .buttonStyle(.bordered).controlSize(.small)
                                .disabled(store.clipboardHistory.isEmpty)
                        }

                        if store.clipboardHistory.isEmpty {
                            Text("Copia cualquier texto y aparecerá aquí. Al tocar 📋 en la Touch Bar eliges y pegas tus últimas 4 copias al instante.")
                                .font(.caption2).foregroundStyle(.secondary)
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(store.clipboardHistory.prefix(8)) { entry in
                                        HStack(spacing: 6) {
                                            Text(entry.text.replacingOccurrences(of: "\n", with: " "))
                                                .font(.caption2).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                            Button("Copiar") { store.copyClipboardEntry(entry.text, andPaste: false) }
                                                .buttonStyle(.bordered).controlSize(.mini)
                                        }
                                    }
                                }
                            }.frame(height: 86)
                        }
                    }
                }
            }
            .padding(.top, 6)
        }
    }

    @ViewBuilder
    private func miniAppCard<Content: View>(
        title: String,
        symbol: String,
        tint: Color,
        kind: RightWidgetKind,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let onBar = store.isRightWidgetEnabled(kind)
        StudioCard(cornerRadius: 14, padding: 13, accentTint: onBar ? tint : nil) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(tint.opacity(onBar ? 0.20 : 0.10))
                            .frame(width: 26, height: 26)
                        Image(systemName: symbol)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .tracking(-0.15)
                    Spacer()
                    Toggle("Touch Bar", isOn: Binding(
                        get: { store.isRightWidgetEnabled(kind) },
                        set: { store.setRightWidgetEnabled(kind, $0) }
                    ))
                    .toggleStyle(.switch).controlSize(.mini)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                }
                Divider().opacity(0.5)
                content()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

struct IdleAndSystemView: View {
    @ObservedObject var store: TouchBarStore

    private let timeoutChoices: [(Int, String)] = [
        (15, "15 seg"), (30, "30 seg"), (45, "45 seg"),
        (60, "1 min"), (120, "2 min"), (300, "5 min")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                // Idle Animation Studio Card
                StudioCard(cornerRadius: 14, padding: 13, accentTint: store.idleConfig.enabled ? .purple : nil) {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            HStack(spacing: 7) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.purple.opacity(0.16)).frame(width: 24, height: 24)
                                    Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.purple)
                                }
                                Text("Animación de reposo en Touch Bar").font(.system(size: 13, weight: .semibold))
                            }
                            Spacer()
                            Toggle("Activar", isOn: Binding(
                                get: { store.idleConfig.enabled },
                                set: { store.idleConfig.enabled = $0; store.syncLiveBar() }
                            )).toggleStyle(.switch).controlSize(.small)

                            Button {
                                store.toggleIdlePreview()
                            } label: {
                                Label(store.isPreviewingIdle ? "Detener en Touch Bar" : "Probar en Touch Bar", systemImage: store.isPreviewingIdle ? "stop.circle.fill" : "play.circle.fill")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(store.isPreviewingIdle ? .orange : .purple)
                            .controlSize(.small)
                        }

                        // Real-time animated strip preview matching physical Touch Bar
                        IdleAnimationPreviewRepresentable(config: store.idleConfig, batteryText: "78%", clockFormat: store.clockFormat)
                            .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .padding(6)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(LinearGradient(colors: [Color(white: 0.13), Color(white: 0.06)], startPoint: .top, endPoint: .bottom))
                            )
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 0.7))

                        HStack(spacing: 6) {
                            Text("Estilo:").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            ForEach(IdleAnimationStyle.allCases) { st in
                                let isSel = (store.idleConfig.style == st)
                                Button {
                                    store.idleConfig.style = st
                                    store.syncLiveBar()
                                } label: {
                                    Label(st.rawValue, systemImage: st.sfSymbol)
                                        .font(.system(size: 11, weight: isSel ? .semibold : .medium))
                                        .padding(.horizontal, 9).padding(.vertical, 4.5)
                                        .background(isSel ? Color.accentColor : Color.primary.opacity(0.06), in: Capsule())
                                        .foregroundStyle(isSel ? .white : .primary)
                                        .shadow(color: isSel ? Color.accentColor.opacity(0.28) : .clear, radius: 4, y: 1)
                                }
                                .buttonStyle(PremiumPressStyle(scale: 0.95))
                            }
                        }

                        HStack(spacing: 12) {
                            HStack(spacing: 6) {
                                Text("Paleta:").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Picker("", selection: Binding(
                                    get: { store.idleConfig.palette },
                                    set: { store.idleConfig.palette = $0; store.syncLiveBar() }
                                )) {
                                    ForEach(IdleColorPalette.allCases) { p in Text(p.rawValue).tag(p) }
                                }.labelsHidden().frame(width: 125)
                            }

                            HStack(spacing: 6) {
                                Text("Activar tras:").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Picker("", selection: Binding(
                                    get: { store.idleConfig.timeoutSeconds },
                                    set: { store.idleConfig.timeoutSeconds = $0; store.syncLiveBar() }
                                )) {
                                    ForEach(timeoutChoices, id: \.0) { sec, lbl in Text(lbl).tag(sec) }
                                }.labelsHidden().frame(width: 92)
                            }

                            HStack(spacing: 5) {
                                Text("Velocidad:").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Slider(value: Binding(
                                    get: { store.idleConfig.speed },
                                    set: { store.idleConfig.speed = $0; store.syncLiveBar() }
                                ), in: 0.4...2.0, step: 0.1)
                                .frame(width: 95)
                            }

                            Spacer()

                            Toggle("Reloj", isOn: Binding(
                                get: { store.idleConfig.showClockOverlay },
                                set: { store.idleConfig.showClockOverlay = $0; store.syncLiveBar() }
                            )).toggleStyle(.switch).controlSize(.small).font(.caption)
                        }
                    }
                }

                // Surface + Launch at Login + Backup
                HStack(alignment: .top, spacing: 11) {
                    StudioCard(cornerRadius: 14, padding: 13) {
                        VStack(alignment: .leading, spacing: 8) {
                            StudioSectionLabel(text: "ESTILO Y DISEÑO", symbol: "paintpalette.fill")
                            Picker("", selection: Binding(get: { store.barTheme }, set: { store.barTheme = $0; store.syncLiveBar(forceRePresent: true) })) {
                                ForEach(TouchBarSurfaceTheme.allCases) { t in Text(t.rawValue).tag(t) }
                            }.pickerStyle(.segmented).labelsHidden()
                            Toggle("Barra completa (1004 px)", isOn: Binding(
                                get: { !store.keepControlStripOnRight },
                                set: { store.keepControlStripOnRight = !$0; store.syncLiveBar(forceRePresent: true) }
                            )).font(.system(size: 12))
                            Toggle("Selector de Perfil a la izquierda", isOn: Binding(
                                get: { store.showProfileSwitcher },
                                set: { store.showProfileSwitcher = $0; store.syncLiveBar(forceRePresent: true) }
                            )).font(.system(size: 12))
                            HStack(spacing: 6) {
                                Image(systemName: "clock").font(.caption).foregroundStyle(.secondary)
                                Text("Formato de hora:").font(.system(size: 11.5))
                                Picker("", selection: Binding(
                                    get: { store.clockFormat },
                                    set: { newFmt in
                                        store.clockFormat = newFmt
                                        if let idx = store.rightWidgets.firstIndex(where: { $0.kind == .clock }) {
                                            let minW = store.rightWidgets[idx].iconOnly ? max(46, newFmt.recommendedWidth - 16) : newFmt.recommendedWidth
                                            if store.rightWidgets[idx].width < minW { store.rightWidgets[idx].width = minW }
                                        }
                                        store.syncLiveBar()
                                    }
                                )) {
                                    ForEach(ClockFormatOption.allCases) { f in Text(f.rawValue).tag(f) }
                                }.labelsHidden().controlSize(.small)
                            }
                            HStack(spacing: 6) {
                                Image(systemName: "sun.max.fill").font(.caption).foregroundStyle(.secondary)
                                Text("Brillo OLED:").font(.system(size: 11.5))
                                Slider(value: Binding(
                                    get: { store.touchBarBrightness },
                                    set: { store.touchBarBrightness = $0; store.syncLiveBar() }
                                ), in: 0.15...1.0, step: 0.05)
                                Text("\(Int(round(store.touchBarBrightness * 100)))%")
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .frame(width: 34, alignment: .trailing)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    StudioCard(cornerRadius: 14, padding: 13) {
                        VStack(alignment: .leading, spacing: 9) {
                            StudioSectionLabel(text: "SISTEMA Y RESPALDO", symbol: "gearshape.fill")
                            Toggle("Iniciar automáticamente con macOS (2.º plano)", isOn: Binding(
                                get: { store.launchAtLogin },
                                set: { store.setLaunchAtLogin($0) }
                            )).font(.system(size: 12))
                            HStack(spacing: 8) {
                                Button { store.exportConfigJSON() } label: { Label("Exportar JSON", systemImage: "square.and.arrow.up") }.buttonStyle(.bordered).controlSize(.small)
                                Button { store.importConfigJSON() } label: { Label("Importar JSON", systemImage: "square.and.arrow.down") }.buttonStyle(.bordered).controlSize(.small)
                            }
                            if store.accessibilityGranted {
                                HStack(spacing: 6) {
                                    Image(systemName: "checkmark.shield.fill").foregroundStyle(.green)
                                    Text("Accesibilidad activa (Ventanas, Corregir y Portapapeles listos)")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.green)
                                }
                                .padding(.horizontal, 8).padding(.vertical, 5)
                                .background(Color.green.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            } else {
                                Button {
                                    store.openAccessibilitySettings()
                                } label: {
                                    Label("Permitir Accesibilidad (Corregir, Ventanas y Atajos)", systemImage: "hand.raised.fill")
                                        .font(.caption2.weight(.semibold))
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.orange)
                                .controlSize(.small)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                // 1-Click Themes
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 11), GridItem(.flexible(), spacing: 11)], spacing: 11) {
                    themeCard("Modo Claro Pastel", "Tonos claros y suaves", .light, [RGBAColor(r: 0.96, g: 0.96, b: 0.98), RGBAColor(r: 0.39, g: 0.76, b: 1.0), RGBAColor(r: 1.0, g: 0.54, b: 0.50), RGBAColor(r: 0.49, g: 0.91, b: 0.67), RGBAColor(r: 1.0, g: 0.81, b: 0.44)])
                    themeCard("Blanco Minimalista", "Teclas blancas limpias", .light, [RGBAColor(r: 1.0, g: 1.0, b: 1.0)])
                    themeCard("OLED Pastel", "Negro OLED + acentos claros", .oled, [RGBAColor(r: 0.39, g: 0.76, b: 1.0), RGBAColor(r: 0.69, g: 0.66, b: 1.0), RGBAColor(r: 0.49, g: 0.91, b: 0.67), RGBAColor(r: 1.0, g: 0.54, b: 0.50)])
                    themeCard("Gris Profesional", "Sobrio y elegante", .frosted, [RGBAColor(r: 0.92, g: 0.93, b: 0.95), RGBAColor(r: 0.39, g: 0.76, b: 1.0), RGBAColor(r: 0.84, g: 0.85, b: 0.88)])
                }
            }
            .padding(.top, 2)
        }
    }

    @ViewBuilder
    private func themeCard(_ title: String, _ desc: String, _ surface: TouchBarSurfaceTheme, _ colors: [RGBAColor]) -> some View {
        Button { store.applyPalette(colors, surface: surface) } label: {
            StudioCard(cornerRadius: 12, padding: 11) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(title).font(.system(size: 12, weight: .semibold))
                        Spacer()
                        Text("Aplicar")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.14), in: Capsule())
                            .foregroundStyle(Color.accentColor)
                    }
                    Text(desc).font(.caption2).foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        ForEach(colors.indices, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(colors[i].swiftColor)
                                .frame(height: 15)
                                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Color.white.opacity(0.30), lineWidth: 0.5))
                        }
                    }
                    .padding(5)
                    .background(surface.stripSwiftColor, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.6))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(PremiumPressStyle(scale: 0.97))
    }
}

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
        setupMenuBar()
        if !startHidden { openEditorWindow() }
        store.syncLiveBar(forceRePresent: true)
    }

    private func setupWakeAndUnlockObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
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
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Abrir editor TouchBar Studio", action: #selector(openEditorWindow), keyEquivalent: "o"))
        menu.addItem(NSMenuItem(title: "Cambiar al siguiente perfil", action: #selector(nextProfile), keyEquivalent: "p"))
        menu.addItem(NSMenuItem(title: "Activar / Pausar Touch Bar", action: #selector(toggleBar), keyEquivalent: "t"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Salir de TouchBar Studio", action: #selector(quitApp), keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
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

    @objc private func quitApp() {
        store.stopCaffeine()
        LiveTouchBarEngine.shared.dismiss()
        NSApp.terminate(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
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
