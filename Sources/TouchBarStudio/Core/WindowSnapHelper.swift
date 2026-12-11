// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import AppKit
import ApplicationServices

// MARK: - Native AXUIElement Window Manager & CGEvent Hotkey Helper (Zero AppleScript!)

@MainActor
enum WindowSnapHelper {
    static func snapFrontmostWindow(_ action: WindowSnapAction) -> String {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            return L10n.t("No active application found", "No hay una aplicación activa")
        }
        let appEl = AXUIElementCreateApplication(app.processIdentifier)
        let appName = app.localizedName ?? L10n.t("the app", "la app")
        guard let win = resolveTargetWindow(for: appEl) else {
            return L10n.t("No active window found in \(appName)", "No se encontró una ventana activa en \(appName)")
        }

        // Native macOS Full Screen toggle (green button / AXFullScreen)
        if action == .fullScreen {
            var fsRef: CFTypeRef?
            let curFS = (AXUIElementCopyAttributeValue(win, "AXFullScreen" as CFString, &fsRef) == .success) && ((fsRef as? Bool) == true)
            let nextFS: CFBoolean = curFS ? kCFBooleanFalse : kCFBooleanTrue
            if AXUIElementSetAttributeValue(win, "AXFullScreen" as CFString, nextFS) == .success {
                return curFS
                    ? L10n.t("Exiting Full Screen (\(appName))", "Saliendo de pantalla completa (\(appName))")
                    : L10n.t("Full Screen (\(appName))", "Pantalla completa (\(appName))")
            }
            var btnRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(win, "AXFullScreenButton" as CFString, &btnRef) == .success,
               let bRef = btnRef {
                let btnEl = bRef as! AXUIElement
                if AXUIElementPerformAction(btnEl, kAXPressAction as CFString) == .success {
                    return L10n.t("Toggled Full Screen (\(appName))", "Pantalla completa alternada (\(appName))")
                }
            }
            _ = postHotkey(key: "f", cmd: true, shift: false, opt: false, ctrl: true)
            return L10n.t("Toggled Full Screen (\(appName))", "Pantalla completa alternada (\(appName))")
        }

        // If window is currently in native full-screen, exit full-screen first
        var fsRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(win, "AXFullScreen" as CFString, &fsRef) == .success,
           let isFS = fsRef as? Bool, isFS {
            AXUIElementSetAttributeValue(win, "AXFullScreen" as CFString, kCFBooleanFalse)
            return L10n.t("Exiting Full Screen in \(appName) — tap again", "Saliendo de pantalla completa en \(appName) — toca de nuevo")
        }

        let primaryH = NSScreen.screens.first?.frame.height ?? 900
        let screen = screenForWindow(win, primaryHeight: primaryH) ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return L10n.t("Display unavailable", "Pantalla no disponible") }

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
            return L10n.t("Window snapped: \(action.label) (\(appName))", "Ventana ajustada: \(action.label) (\(appName))")
        }
        return L10n.t("Could not move \(appName) window", "No se pudo mover la ventana de \(appName)")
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

