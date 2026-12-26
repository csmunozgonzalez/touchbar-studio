// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import SwiftUI
import AppKit

// MARK: - Studio Design System (Zero @State, Pure SwiftUI)

/// Colors that sit behind white text keep at least a 4.5:1 contrast.
enum StudioBrand {
    static let cyan = Color(red: 0.20, green: 0.74, blue: 1.00)
    static let indigo = Color(red: 0.42, green: 0.34, blue: 0.98)
    static let update = Color(red: 0.10, green: 0.50, blue: 0.22)

    /// Indigo for small text, darker on light backgrounds and lighter on dark ones.
    static let accentText = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.74, green: 0.70, blue: 1.00, alpha: 1)
            : NSColor(srgbRed: 0.33, green: 0.24, blue: 0.82, alpha: 1)
    })

    static let actionGradient = LinearGradient(
        colors: [Color(red: 0.08, green: 0.44, blue: 0.90), Color(red: 0.45, green: 0.33, blue: 0.98)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

struct StudioAuroraBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            if colorScheme == .dark {
                LinearGradient(
                    colors: [
                        Color(red: 0.08, green: 0.06, blue: 0.16),
                        Color(red: 0.06, green: 0.06, blue: 0.12),
                        Color(red: 0.05, green: 0.08, blue: 0.13)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                RadialGradient(
                    colors: [Color(red: 0.82, green: 0.24, blue: 0.68).opacity(0.22), Color.clear],
                    center: UnitPoint(x: 0.88, y: 0.12),
                    startRadius: 10,
                    endRadius: 420
                )

                RadialGradient(
                    colors: [Color(red: 0.16, green: 0.66, blue: 1.00).opacity(0.18), Color.clear],
                    center: UnitPoint(x: 0.14, y: 0.14),
                    startRadius: 10,
                    endRadius: 380
                )

                RadialGradient(
                    colors: [Color(red: 0.10, green: 0.80, blue: 0.68).opacity(0.12), Color.clear],
                    center: UnitPoint(x: 0.72, y: 0.92),
                    startRadius: 10,
                    endRadius: 360
                )
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.965, green: 0.972, blue: 0.995),
                        Color(red: 0.962, green: 0.955, blue: 0.988),
                        Color(red: 0.948, green: 0.975, blue: 0.988)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                RadialGradient(
                    colors: [Color(red: 0.84, green: 0.42, blue: 0.86).opacity(0.13), Color.clear],
                    center: UnitPoint(x: 0.88, y: 0.10),
                    startRadius: 10,
                    endRadius: 400
                )

                RadialGradient(
                    colors: [Color(red: 0.24, green: 0.72, blue: 1.00).opacity(0.14), Color.clear],
                    center: UnitPoint(x: 0.12, y: 0.12),
                    startRadius: 10,
                    endRadius: 380
                )

                RadialGradient(
                    colors: [Color(red: 0.18, green: 0.84, blue: 0.72).opacity(0.09), Color.clear],
                    center: UnitPoint(x: 0.76, y: 0.92),
                    startRadius: 10,
                    endRadius: 360
                )
            }
        }
        .ignoresSafeArea()
    }
}

struct StudioJewelIcon: View {
    let symbol: String
    let topColor: Color
    let bottomColor: Color
    var size: CGFloat = 28
    var active: Bool = true

    var body: some View {
        let radius = size * 0.30
        ZStack {
            if active {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [topColor, bottomColor],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: radius * 0.82, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.38), Color.white.opacity(0.0)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .padding(1.5)
                            .frame(height: size * 0.48),
                        alignment: .top
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.55), Color.white.opacity(0.12)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.75
                            )
                    )
                    .shadow(color: bottomColor.opacity(0.42), radius: 5, x: 0, y: 2.5)
            } else {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(bottomColor.opacity(0.12))
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(bottomColor.opacity(0.22), lineWidth: 0.75)
                    )
            }

            Image(systemName: symbol)
                .font(.system(size: size * 0.46, weight: .semibold))
                .foregroundStyle(active ? Color.white : bottomColor)
                .shadow(color: active ? Color.black.opacity(0.22) : .clear, radius: 1.5, y: 1)
        }
        .frame(width: size, height: size)
    }
}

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
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat = 15
    var padding: CGFloat = 12
    var accentTint: Color? = nil
    let content: Content

    init(cornerRadius: CGFloat = 15, padding: CGFloat = 12, accentTint: Color? = nil, @ViewBuilder content: () -> Content) {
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
                        .fill(colorScheme == .dark ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.regularMaterial))
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            colorScheme == .dark
                                ? Color.white.opacity(0.035)
                                : Color.white.opacity(0.42)
                        )
                    if let tint = accentTint {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        tint.opacity(colorScheme == .dark ? 0.18 : 0.11),
                                        tint.opacity(0.02),
                                        Color.clear
                                    ],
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
                            colors: colorScheme == .dark
                                ? [Color.white.opacity(0.22), Color.white.opacity(0.08), Color.white.opacity(0.04)]
                                : [Color.white.opacity(0.85), Color.black.opacity(0.06), Color.black.opacity(0.08)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
            )
            .shadow(
                color: colorScheme == .dark ? Color.black.opacity(0.28) : Color(red: 0.14, green: 0.12, blue: 0.30).opacity(0.07),
                radius: colorScheme == .dark ? 14 : 10,
                x: 0,
                y: 5
            )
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
                    .foregroundStyle(StudioBrand.accentText)
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.35)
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
