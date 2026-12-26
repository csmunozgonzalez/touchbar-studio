// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import SwiftUI
import AppKit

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
                        Text(store.liveBarEnabled ? L10n.t("Live Touch Bar", "Touch Bar en vivo") : L10n.t("Paused", "En pausa"))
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
                            .help(L10n.t("Create new profile", "Crear nuevo perfil"))
                        }
                    }

                    Spacer(minLength: 4)

                    Button {
                        store.toggleIdlePreview()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: store.isPreviewingIdle ? "stop.fill" : "sparkles")
                                .font(.system(size: 10, weight: .semibold))
                            Text(store.isPreviewingIdle ? L10n.t("Exit Idle", "Salir reposo") : L10n.t("Preview Idle", "Probar reposo"))
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background((store.isPreviewingIdle ? Color.orange : Color.purple).opacity(0.16), in: Capsule())
                        .foregroundStyle(store.isPreviewingIdle ? Color.orange : StudioBrand.accentText)
                    }
                    .buttonStyle(PremiumPressStyle())

                    Toggle(L10n.t("Active", "Activa"), isOn: Binding(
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
                                    .help(L10n.t("Click to customize this profile", "Clic para personalizar este perfil"))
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
            case .media: return w.iconOnly ? nil : L10n.t("Music", "Música")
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

