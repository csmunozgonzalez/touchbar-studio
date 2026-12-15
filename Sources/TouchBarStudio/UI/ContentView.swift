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
            // Subtle atmospheric studio canvas
            LinearGradient(
                colors: [
                    Color(nsColor: .windowBackgroundColor),
                    Color.accentColor.opacity(0.035),
                    Color(nsColor: .windowBackgroundColor)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 11) {
                // Integrated Glass Titlebar Chrome (respecting macOS traffic lights)
                HStack(spacing: 12) {
                    Spacer().frame(width: 62)

                    // Brand Mark
                    HStack(spacing: 9) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [Color(red: 0.22, green: 0.72, blue: 1.0), Color(red: 0.24, green: 0.42, blue: 0.98)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 30, height: 30)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.75)
                                )
                                .shadow(color: Color.blue.opacity(0.30), radius: 5, y: 2)
                            Image(systemName: "slider.horizontal.below.rectangle")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                        }

                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 5) {
                                Text("TouchBar Studio")
                                    .font(.system(size: 14, weight: .bold))
                                    .tracking(-0.3)
                                Text("v" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1.2"))
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 5).padding(.vertical, 1.5)
                                    .background(Color.accentColor.opacity(0.14), in: Capsule())
                                    .foregroundStyle(Color.accentColor)
                            }
                            Text(L10n.t("Native Touch Bar control center", "Control nativo de tu Touch Bar"))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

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
                                }
                                .padding(.horizontal, 11).padding(.vertical, 6)
                                .background {
                                    if isSel {
                                        Capsule()
                                            .fill(Color.accentColor)
                                            .shadow(color: Color.accentColor.opacity(0.32), radius: 5, y: 1.5)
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
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.7))
                    .animation(.spring(response: 0.28, dampingFraction: 1.0), value: store.selectedTab)

                    Spacer()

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
                            Text(L10n.t("Refresh", "Refrescar")).font(.system(size: 11.5, weight: .semibold))
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .foregroundStyle(.white)
                        .background(
                            LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.82)], startPoint: .top, endPoint: .bottom),
                            in: Capsule()
                        )
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.7))
                        .shadow(color: Color.accentColor.opacity(0.28), radius: 5, y: 2)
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

