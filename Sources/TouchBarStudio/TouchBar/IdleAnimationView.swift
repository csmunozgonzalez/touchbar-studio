// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import SwiftUI
import AppKit
import QuartzCore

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
            if self.onWake == nil, let win = self.window, (!win.isVisible || win.isMiniaturized) { return }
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
        fmt.locale = L10n.locale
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

