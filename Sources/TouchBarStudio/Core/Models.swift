// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import SwiftUI
import AppKit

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

    static var presets: [(String, RGBAColor)] {
        [
            (L10n.t("Sky Blue", "Azul Cielo"), RGBAColor(r: 0.39, g: 0.76, b: 1.0)),
            (L10n.t("Mint", "Menta"), RGBAColor(r: 0.49, g: 0.91, b: 0.67)),
            (L10n.t("Coral", "Coral"), RGBAColor(r: 1.0, g: 0.54, b: 0.50)),
            (L10n.t("Amber", "Ámbar"), RGBAColor(r: 1.0, g: 0.81, b: 0.44)),
            (L10n.t("Lavender", "Lavanda"), RGBAColor(r: 0.69, g: 0.66, b: 1.0)),
            (L10n.t("White", "Blanco"), RGBAColor(r: 0.96, g: 0.96, b: 0.98)),
            (L10n.t("Light Gray", "Gris Claro"), RGBAColor(r: 0.84, g: 0.85, b: 0.88)),
            (L10n.t("Graphite", "Grafito"), RGBAColor(r: 0.22, g: 0.22, b: 0.24)),
            (L10n.t("Blue", "Azul"), RGBAColor(r: 0.0, g: 0.48, b: 1.0)),
            (L10n.t("Green", "Verde"), RGBAColor(r: 0.20, g: 0.78, b: 0.35)),
            (L10n.t("Orange", "Naranja"), RGBAColor(r: 1.0, g: 0.58, b: 0.15)),
            (L10n.t("Purple", "Púrpura"), RGBAColor(r: 0.69, g: 0.32, b: 0.87))
        ]
    }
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
        case .app: return L10n.t("Application", "Aplicación")
        case .fileOrFolder: return L10n.t("File / Folder", "Carpeta / Archivo")
        case .webURL: return L10n.t("Web Page (URL)", "Página Web (URL)")
        case .hotkey: return L10n.t("Keyboard Shortcut", "Atajo de Teclado")
        case .windowAction: return L10n.t("Window Management", "Gestión de Ventana")
        case .macShortcut: return L10n.t("macOS Shortcut", "Atajo de macOS")
        case .customScript: return L10n.t("Shell Script (zsh)", "Script (zsh)")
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
        case .leftHalf: return L10n.t("Left Half", "Mitad Izquierda")
        case .rightHalf: return L10n.t("Right Half", "Mitad Derecha")
        case .maximize: return L10n.t("Maximize (Full Screen Area)", "Maximizar (Toda la pantalla)")
        case .center: return L10n.t("Center (78%)", "Centrar (78%)")
        case .fullScreen: return L10n.t("Full Screen (macOS)", "Pantalla completa (macOS)")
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
    var localizedName: String {
        switch self {
        case .light: return L10n.t("Light Mode", "Modo Claro")
        case .oled: return L10n.t("OLED Black", "Negro OLED")
        case .frosted: return L10n.t("Soft Gray", "Gris Suave")
        }
    }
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
    var localizedName: String {
        switch self {
        case .light: return L10n.t("Light", "Claro")
        case .dark: return L10n.t("Dark", "Oscuro")
        case .system: return L10n.t("System", "Sistema")
        }
    }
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
        case .media: return L10n.t("Music", "Música")
        case .cpu: return L10n.t("CPU Monitor", "Monitor CPU")
        case .pomodoro: return "Pomodoro"
        case .caffeine: return L10n.t("Caffeine", "Cafeína")
        case .stopwatch: return L10n.t("Stopwatch", "Cronómetro")
        case .clipboard: return L10n.t("Clipboard", "Portapapeles")
        case .todo: return L10n.t("Mini To-Do", "Mini Tareas")
        case .weather: return L10n.t("Weather", "Clima")
        case .mic: return L10n.t("Microphone", "Micrófono")
        case .volume: return L10n.t("Volume", "Volumen")
        case .brightness: return L10n.t("Brightness", "Brillo")
        case .battery: return L10n.t("Battery", "Batería")
        case .clock: return L10n.t("Clock", "Reloj")
        case .autocorrect: return L10n.t("Spell Check", "Corregir")
        case .screenshot: return L10n.t("Screenshot", "Captura")
        case .lock: return L10n.t("Lock Screen", "Bloquear")
        case .pinnedApp: return L10n.t("Pinned App", "App fija")
        case .pinnedScript: return L10n.t("Pinned Script", "Script fijo")
        case .close: return L10n.t("Hide (✕)", "Ocultar (✕)")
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
        case .clock: return L10n.t("Time only (no icon)", "Solo hora (sin ícono)")
        case .battery: return L10n.t("Battery icon only", "Solo ícono de batería")
        case .media: return L10n.t("Play/Pause icon only", "Solo ícono Play/Pausa")
        case .todo: return L10n.t("Tasks icon only", "Solo ícono de tareas")
        case .weather: return L10n.t("Temperature only", "Solo temperatura")
        default: return L10n.t("Icon only", "Solo ícono")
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

    var localizedName: String {
        switch self {
        case .aurora: return L10n.t("Fluid Aurora", "Aurora Fluida")
        case .waves: return L10n.t("Neon Waves", "Olas de Neón")
        case .stars: return L10n.t("Particles", "Partículas")
        case .pulse: return L10n.t("Equalizer", "Ecualizador")
        case .zenClock: return L10n.t("Zen Clock", "Reloj Zen")
        }
    }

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

    var localizedName: String {
        switch self {
        case .pastel: return L10n.t("Light Pastel", "Pastel Claro")
        case .ocean: return L10n.t("Ocean", "Océano")
        case .sunset: return L10n.t("Sunset", "Atardecer")
        case .neon: return L10n.t("OLED Neon", "Neón OLED")
        case .minimal: return L10n.t("Minimal", "Minimalista")
        }
    }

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
    var clipboardHistoryEnabled: Bool = false // Compatibility only. Consent is local.
    var weatherCity: String = ""
    var weatherUseFahrenheit: Bool = false
    var todos: [TodoItem] = []

    static let soundChoices: [String] = ["Glass", "Hero", "Ping", "Submarine", "Funk", "Pop", "Purr", "Sin sonido"]

    static func soundDisplayName(_ choice: String) -> String {
        if choice == "Sin sonido" {
            return L10n.t("Silent", "Sin sonido")
        }
        return choice
    }
}

enum ClockFormatOption: String, Codable, CaseIterable, Identifiable {
    case h24 = "24h (19:30)"
    case h24Sec = "24h + seg (19:30:45)"
    case h12 = "12h AM/PM (7:30 PM)"
    case h12Compact = "12h compacto (7:30)"
    case day24 = "Día + 24h (Jue 19:30)"
    case day12 = "Día + 12h (Jue 7:30 PM)"

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .h24: return "24h (19:30)"
        case .h24Sec: return L10n.t("24h + sec (19:30:45)", "24h + seg (19:30:45)")
        case .h12: return "12h AM/PM (7:30 PM)"
        case .h12Compact: return L10n.t("12h compact (7:30)", "12h compacto (7:30)")
        case .day24: return L10n.t("Day + 24h (Thu 19:30)", "Día + 24h (Jue 19:30)")
        case .day12: return L10n.t("Day + 12h (Thu 7:30 PM)", "Día + 12h (Jue 7:30 PM)")
        }
    }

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
            let dayFmt = DateFormatter(); dayFmt.locale = L10n.locale; dayFmt.dateFormat = "EEE"
            let d = dayFmt.string(from: date).replacingOccurrences(of: ".", with: "").capitalized
            timeFmt.dateFormat = "HH:mm"
            return "\(d) \(timeFmt.string(from: date))"
        case .day12:
            let dayFmt = DateFormatter(); dayFmt.locale = L10n.locale; dayFmt.dateFormat = "EEE"
            let d = dayFmt.string(from: date).replacingOccurrences(of: ".", with: "").capitalized
            timeFmt.dateFormat = "h:mm a"
            return "\(d) \(timeFmt.string(from: date))"
        }
    }
}

struct StudioConfigV3: Codable {
    var schemaVersion: Int? = 3
    var authorizationScope: UUID? = nil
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
    var appLanguage: AppLanguage? = nil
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

