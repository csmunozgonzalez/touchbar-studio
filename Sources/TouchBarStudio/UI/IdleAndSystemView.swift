// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import SwiftUI

struct IdleAndSystemView: View {
    @ObservedObject var store: TouchBarStore

    private var timeoutChoices: [(Int, String)] {
        [
            (15, L10n.t("15 sec", "15 seg")), (30, L10n.t("30 sec", "30 seg")), (45, L10n.t("45 sec", "45 seg")),
            (60, "1 min"), (120, "2 min"), (300, "5 min")
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                // Idle Animation Studio Card
                StudioCard(cornerRadius: 14, padding: 13, accentTint: store.idleConfig.enabled ? .purple : nil) {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            HStack(spacing: 8) {
                                StudioJewelIcon(
                                    symbol: "sparkles",
                                    topColor: Color(red: 0.84, green: 0.44, blue: 1.00),
                                    bottomColor: Color(red: 0.50, green: 0.22, blue: 0.94),
                                    size: 27,
                                    active: store.idleConfig.enabled
                                )
                                Text(L10n.t("Touch Bar Idle Animation", "Animación de reposo en Touch Bar")).font(.system(size: 13, weight: .semibold))
                            }
                            Spacer()
                            Toggle(L10n.t("Enable", "Activar"), isOn: Binding(
                                get: { store.idleConfig.enabled },
                                set: { store.idleConfig.enabled = $0; store.syncLiveBar() }
                            )).toggleStyle(.switch).controlSize(.small)

                            Button {
                                store.toggleIdlePreview()
                            } label: {
                                Label(
                                    store.isPreviewingIdle
                                        ? L10n.t("Stop on Touch Bar", "Detener en Touch Bar")
                                        : L10n.t("Preview on Touch Bar", "Probar en Touch Bar"),
                                    systemImage: store.isPreviewingIdle ? "stop.circle.fill" : "play.circle.fill"
                                )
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
                            Text(L10n.t("Style:", "Estilo:")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            ForEach(IdleAnimationStyle.allCases) { st in
                                let isSel = (store.idleConfig.style == st)
                                Button {
                                    store.idleConfig.style = st
                                    store.syncLiveBar()
                                } label: {
                                    Label(st.localizedName, systemImage: st.sfSymbol)
                                        .font(.system(size: 11, weight: isSel ? .semibold : .medium))
                                        .padding(.horizontal, 9).padding(.vertical, 4.5)
                                        .background {
                                            if isSel {
                                                Capsule()
                                                    .fill(StudioBrand.actionGradient)
                                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.6))
                                                    .shadow(color: StudioBrand.indigo.opacity(0.36), radius: 5, y: 1.5)
                                            } else {
                                                Capsule().fill(Color.primary.opacity(0.06))
                                            }
                                        }
                                        .foregroundStyle(isSel ? .white : .primary)
                                }
                                .buttonStyle(PremiumPressStyle(scale: 0.95))
                            }
                        }

                        HStack(spacing: 12) {
                            HStack(spacing: 6) {
                                Text(L10n.t("Palette:", "Paleta:")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Picker("", selection: Binding(
                                    get: { store.idleConfig.palette },
                                    set: { store.idleConfig.palette = $0; store.syncLiveBar() }
                                )) {
                                    ForEach(IdleColorPalette.allCases) { p in Text(p.localizedName).tag(p) }
                                }.labelsHidden().frame(width: 125).id(store.appLanguage)
                            }

                            HStack(spacing: 6) {
                                Text(L10n.t("Start after:", "Activar tras:")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Picker("", selection: Binding(
                                    get: { store.idleConfig.timeoutSeconds },
                                    set: { store.idleConfig.timeoutSeconds = $0; store.syncLiveBar() }
                                )) {
                                    ForEach(timeoutChoices, id: \.0) { sec, lbl in Text(lbl).tag(sec) }
                                }.labelsHidden().frame(width: 92).id(store.appLanguage)
                            }

                            HStack(spacing: 5) {
                                Text(L10n.t("Speed:", "Velocidad:")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Slider(value: Binding(
                                    get: { store.idleConfig.speed },
                                    set: { store.idleConfig.speed = $0; store.syncLiveBar() }
                                ), in: 0.4...2.0, step: 0.1)
                                .frame(width: 95)
                            }

                            Spacer()

                            Toggle(L10n.t("Clock", "Reloj"), isOn: Binding(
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
                            StudioSectionLabel(text: L10n.t("STYLE & LAYOUT", "ESTILO Y DISEÑO"), symbol: "paintpalette.fill")
                            Picker("", selection: Binding(get: { store.barTheme }, set: { store.barTheme = $0; store.syncLiveBar(forceRePresent: true) })) {
                                ForEach(TouchBarSurfaceTheme.allCases) { t in Text(t.localizedName).tag(t) }
                            }.pickerStyle(.segmented).labelsHidden().id(store.appLanguage)
                            Toggle(L10n.t("Full-width bar (1004 px)", "Barra completa (1004 px)"), isOn: Binding(
                                get: { !store.keepControlStripOnRight },
                                set: { store.keepControlStripOnRight = !$0; store.syncLiveBar(forceRePresent: true) }
                            )).font(.system(size: 12))
                            Toggle(L10n.t("Profile switcher on left", "Selector de Perfil a la izquierda"), isOn: Binding(
                                get: { store.showProfileSwitcher },
                                set: { store.showProfileSwitcher = $0; store.syncLiveBar(forceRePresent: true) }
                            )).font(.system(size: 12))
                            HStack(spacing: 6) {
                                Image(systemName: "clock").font(.caption).foregroundStyle(.secondary)
                                Text(L10n.t("Clock format:", "Formato de hora:")).font(.system(size: 11.5))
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
                                    ForEach(ClockFormatOption.allCases) { f in Text(f.localizedName).tag(f) }
                                }.labelsHidden().controlSize(.small).id(store.appLanguage)
                            }
                            HStack(spacing: 6) {
                                Image(systemName: "sun.max.fill").font(.caption).foregroundStyle(.secondary)
                                Text(L10n.t("OLED brightness:", "Brillo OLED:")).font(.system(size: 11.5))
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
                            StudioSectionLabel(text: L10n.t("SYSTEM & BACKUP", "SISTEMA Y RESPALDO"), symbol: "gearshape.fill")
                            HStack(spacing: 6) {
                                Image(systemName: "globe").font(.caption).foregroundStyle(.secondary)
                                Text(L10n.t("Language:", "Idioma:")).font(.system(size: 11.5))
                                Picker("", selection: Binding(
                                    get: { store.appLanguage },
                                    set: { store.setLanguage($0) }
                                )) {
                                    ForEach(AppLanguage.allCases) { lang in Text(lang.displayName).tag(lang) }
                                }.labelsHidden().controlSize(.small).id(store.appLanguage)
                            }
                            Toggle(L10n.t("Launch automatically at login (background)", "Iniciar automáticamente con macOS (2.º plano)"), isOn: Binding(
                                get: { store.launchAtLogin },
                                set: { store.setLaunchAtLogin($0) }
                            )).font(.system(size: 12))
                            HStack(spacing: 8) {
                                Button { store.exportConfigJSON() } label: { Label(L10n.t("Export JSON", "Exportar JSON"), systemImage: "square.and.arrow.up") }.buttonStyle(.bordered).controlSize(.small)
                                Button { store.importConfigJSON() } label: { Label(L10n.t("Import JSON", "Importar JSON"), systemImage: "square.and.arrow.down") }.buttonStyle(.bordered).controlSize(.small)
                                if let update = store.availableUpdate {
                                    Button { store.openAvailableUpdate() } label: {
                                        Label(L10n.t("Download v\(update.version)", "Descargar v\(update.version)"), systemImage: "arrow.down.circle.fill")
                                    }
                                    .buttonStyle(.borderedProminent).tint(StudioBrand.update).controlSize(.small)
                                } else {
                                    Button { store.checkForUpdates(userInitiated: true) } label: {
                                        Label(store.isCheckingUpdates ? L10n.t("Checking…", "Buscando…") : L10n.t("Check Updates", "Actualizaciones"), systemImage: "arrow.triangle.2.circlepath")
                                    }
                                    .buttonStyle(.bordered).controlSize(.small).disabled(store.isCheckingUpdates)
                                }
                            }
                            if let updateMsg = store.lastUpdateStatusText {
                                Text(updateMsg).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                            }
                            HStack {
                                Button(L10n.t("Review actions", "Revisar acciones")) { store.reviewActions() }
                                Button(L10n.t("Restore backup", "Restaurar respaldo")) { store.restoreBackup() }
                                if store.needsRecovery {
                                    Button(L10n.t("Reset", "Restablecer")) { store.resetConfiguration() }
                                } else if store.persistenceError != nil {
                                    Button(L10n.t("Retry", "Reintentar")) { store.saveConfigImmediate() }
                                }
                            }.controlSize(.small)
                            if let error = store.persistenceError {
                                Text(error).font(.caption).foregroundStyle(.orange)
                            }
                            if store.accessibilityGranted {
                                HStack(spacing: 6) {
                                    Image(systemName: "checkmark.shield.fill").foregroundStyle(.green)
                                    Text(L10n.t("Accessibility active (Windows, Spell Check & Clipboard ready)", "Accesibilidad activa (Ventanas, Corregir y Portapapeles listos)"))
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.green)
                                }
                                .padding(.horizontal, 8).padding(.vertical, 5)
                                .background(Color.green.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            } else {
                                Button {
                                    store.openAccessibilitySettings()
                                } label: {
                                    Label(L10n.t("Allow Accessibility (Spell Check, Windows & Hotkeys)", "Permitir Accesibilidad (Corregir, Ventanas y Atajos)"), systemImage: "hand.raised.fill")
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
                    themeCard(L10n.t("Light Pastel", "Modo Claro Pastel"), L10n.t("Soft, bright tones", "Tonos claros y suaves"), .light, [RGBAColor(r: 0.96, g: 0.96, b: 0.98), RGBAColor(r: 0.39, g: 0.76, b: 1.0), RGBAColor(r: 1.0, g: 0.54, b: 0.50), RGBAColor(r: 0.49, g: 0.91, b: 0.67), RGBAColor(r: 1.0, g: 0.81, b: 0.44)])
                    themeCard(L10n.t("Minimal White", "Blanco Minimalista"), L10n.t("Clean white keycaps", "Teclas blancas limpias"), .light, [RGBAColor(r: 1.0, g: 1.0, b: 1.0)])
                    themeCard("OLED Pastel", L10n.t("True black OLED + bright accents", "Negro OLED + acentos claros"), .oled, [RGBAColor(r: 0.39, g: 0.76, b: 1.0), RGBAColor(r: 0.69, g: 0.66, b: 1.0), RGBAColor(r: 0.49, g: 0.91, b: 0.67), RGBAColor(r: 1.0, g: 0.54, b: 0.50)])
                    themeCard(L10n.t("Studio Gray", "Gris Profesional"), L10n.t("Clean & understated", "Sobrio y elegante"), .frosted, [RGBAColor(r: 0.92, g: 0.93, b: 0.95), RGBAColor(r: 0.39, g: 0.76, b: 1.0), RGBAColor(r: 0.84, g: 0.85, b: 0.88)])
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
                        Text(L10n.t("Apply", "Aplicar"))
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

