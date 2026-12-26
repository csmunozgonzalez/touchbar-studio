// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import SwiftUI

struct ContentView: View {
    @ObservedObject var store: TouchBarStore

    var preferredScheme: ColorScheme? {
        switch store.appAppearance {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }

    private var navTabs: [(Int, String, String)] {
        [
            (0, L10n.t("Buttons", "Botones"), "rectangle.compress.vertical"),
            (1, L10n.t("Right Dock", "Derecha"), "sidebar.right"),
            (2, "Mini-Apps", "square.grid.2x2.fill"),
            (3, L10n.t("System", "Sistema"), "sparkles")
        ]
    }

    var body: some View {
        ZStack {
            // Soft aurora canvas for light and dark mode
            StudioAuroraBackground()

            VStack(spacing: 11) {
                // Integrated Glass Titlebar Chrome (respecting macOS traffic lights)
                HStack(spacing: 12) {
                    Spacer().frame(width: 62)

                    // Brand mark: the app icon
                    HStack(spacing: 9) {
                        Group {
                            if let appIcon = NSApp.applicationIconImage {
                                Image(nsImage: appIcon)
                                    .resizable()
                                    .interpolation(.high)
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 34, height: 34)
                                    .shadow(color: StudioBrand.indigo.opacity(0.35), radius: 6, y: 2)
                            } else {
                                StudioJewelIcon(
                                    symbol: "slider.horizontal.below.rectangle",
                                    topColor: StudioBrand.cyan,
                                    bottomColor: StudioBrand.indigo,
                                    size: 30
                                )
                            }
                        }

                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 5) {
                                Text("TouchBar Studio")
                                    .font(.system(size: 14, weight: .bold))
                                    .tracking(-0.3)
                                Text("v" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.2.1"))
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 5.5).padding(.vertical, 1.5)
                                    .background(StudioBrand.indigo.opacity(0.16), in: Capsule())
                                    .foregroundStyle(StudioBrand.accentText)
                            }
                            // The update notice takes the place of the subtitle so the tabs keep their width
                            if let update = store.availableUpdate {
                                Button { store.openAvailableUpdate() } label: {
                                    Label(L10n.t("Download v\(update.version)", "Descargar v\(update.version)"), systemImage: "arrow.down.circle.fill")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 7).padding(.vertical, 1.5)
                                        .background(StudioBrand.update, in: Capsule())
                                }
                                .buttonStyle(PremiumPressStyle(scale: 0.94))
                                .help(L10n.t("Download \(update.summary) on GitHub", "Descargar \(update.summary) en GitHub"))
                            } else {
                                Text(L10n.t("Native Touch Bar control center", "Control nativo de tu Touch Bar"))
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .lineLimit(1)
                    }
                    .fixedSize()

                    Spacer(minLength: 6)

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
                                        .lineLimit(1).minimumScaleFactor(0.8)
                                }
                                .padding(.horizontal, 8).padding(.vertical, 6)
                                .background {
                                    if isSel {
                                        Capsule()
                                            .fill(StudioBrand.actionGradient)
                                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.32), lineWidth: 0.7))
                                            .shadow(color: StudioBrand.indigo.opacity(0.42), radius: 6, y: 2)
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
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75))
                    .animation(.spring(response: 0.28, dampingFraction: 1.0), value: store.selectedTab)
                    .layoutPriority(1)

                    Spacer(minLength: 6)

                    // Compact Language Switcher Menu (Auto / English / Español)
                    Menu {
                        ForEach(AppLanguage.allCases) { lang in
                            Button {
                                store.setLanguage(lang)
                            } label: {
                                if store.appLanguage == lang {
                                    Label(lang.displayName, systemImage: "checkmark")
                                } else {
                                    Text(lang.displayName)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "globe")
                                .font(.system(size: 11, weight: .semibold))
                            Text(L10n.isSpanish ? "ES" : "EN")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 28)
                        .background(.regularMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.7))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help(L10n.t("Language: \(store.appLanguage.displayName)", "Idioma: \(store.appLanguage.displayName)"))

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
                    .help(L10n.t("Window appearance: \(store.appAppearance.localizedName)", "Apariencia de la ventana: \(store.appAppearance.localizedName)"))

                    // Prominent Refresh Pill
                    Button {
                        store.isPreviewingIdle = false
                        store.liveBarEnabled = true
                        store.saveConfigImmediate()
                        store.syncLiveBar(forceRePresent: true)
                        let fmt = DateFormatter(); fmt.dateFormat = "HH:mm:ss"
                        store.statusMessage = L10n.t(
                            "Touch Bar reactivated and refreshed (\(fmt.string(from: Date())))",
                            "Barra reactivada y refrescada (\(fmt.string(from: Date())))"
                        )
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .bold))
                            Text(L10n.t("Refresh", "Refrescar")).lineLimit(1).fixedSize()
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .foregroundStyle(.white)
                        .background(StudioBrand.actionGradient, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.30), lineWidth: 0.75))
                        .shadow(color: StudioBrand.indigo.opacity(0.38), radius: 6, y: 2)
                    }
                    .buttonStyle(PremiumPressStyle())
                }
                .padding(.top, 2)

                LiveTouchBarPreviewBar(store: store)

                if store.needsRecovery {
                    HStack {
                        Text(L10n.t("Saving paused to protect your file.", "Guardado en pausa para proteger tu archivo."))
                        Button(L10n.t("Recovery options", "Opciones de recuperación")) { store.selectedTab = 3 }
                    }.font(.caption)
                } else if store.showClipboardChoice {
                    HStack {
                        Text(L10n.t("History is off. Store new copies in memory? These may include secrets.",
                                    "Historial desactivado. ¿Guardar nuevas copias en memoria? Pueden incluir datos sensibles."))
                        Button(L10n.t("Keep off", "Dejar desactivado")) { store.setClipboardConsent(false) }
                        Button(L10n.t("Enable", "Activar")) { store.setClipboardConsent(true) }
                    }.font(.caption)
                }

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
                    Image(systemName: store.persistenceError == nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(store.persistenceError == nil ? Color.green : Color.orange)
                        .font(.system(size: 11))
                    Text(store.persistenceError ?? store.statusMessage)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    if store.accessibilityGranted {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.shield.fill").font(.system(size: 10))
                            Text(L10n.t("Accessibility active", "Accesibilidad activa")).font(.system(size: 10.5, weight: .semibold))
                        }
                        .foregroundStyle(.green)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.green.opacity(0.12), in: Capsule())
                    } else {
                        Button { store.openAccessibilitySettings() } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "hand.raised.fill").font(.system(size: 10))
                                Text(L10n.t("Enable Accessibility", "Activar Accesibilidad")).font(.system(size: 10.5, weight: .semibold))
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

