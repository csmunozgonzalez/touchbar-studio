// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import AppKit
import QuartzCore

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

