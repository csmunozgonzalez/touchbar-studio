// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import SwiftUI
import AppKit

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

