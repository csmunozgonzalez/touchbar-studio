// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import AppKit

// MARK: - Icon Helper

enum IconHelper {
    static var sfChoices: [(String, String)] {
        [
            ("gearshape", L10n.t("System", "Sistema")),
            ("cpu", "CPU"),
            ("mic.fill", L10n.t("Microphone", "Micrófono")),
            ("folder.fill", L10n.t("Folder", "Carpeta")),
            ("terminal.fill", "Terminal"),
            ("circle.lefthalf.filled", L10n.t("Theme", "Tema")),
            ("sparkles", L10n.t("AI", "IA")),
            ("globe", "Web"),
            ("keyboard", L10n.t("Shortcut", "Atajo")),
            ("bolt.fill", L10n.t("Action", "Acción")),
            ("timer", "Pomodoro"),
            ("play.fill", "Play"),
            ("camera.fill", L10n.t("Screenshot", "Captura")),
            ("lock.fill", L10n.t("Lock", "Bloquear")),
            ("rectangle.lefthalf.filled", L10n.t("Left Half", "Ventana Izq")),
            ("rectangle.righthalf.filled", L10n.t("Right Half", "Ventana Der")),
            ("textformat.abc.dottedunderline", L10n.t("Spell Check", "Ortografía"))
        ]
    }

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

