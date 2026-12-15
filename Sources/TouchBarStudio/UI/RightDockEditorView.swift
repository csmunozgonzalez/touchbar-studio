// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import SwiftUI
import AppKit

struct RightDockEditorView: View {
    @ObservedObject var store: TouchBarStore

    var selectedBinding: Binding<RightWidgetItem>? {
        guard let id = store.selectedRightID,
              let idx = store.rightWidgets.firstIndex(where: { $0.id == id }) else { return nil }
        return $store.rightWidgets[idx]
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L10n.t("Pinned (Right)", "Fijos (Derecha)")).font(.caption.weight(.semibold))
                    Spacer()
                    Menu {
                        Section(L10n.t("Pinned actions (all profiles)", "Acciones fijas (en todos los perfiles)")) {
                            Button { store.addRightWidget(kind: .autocorrect) } label: { Label(L10n.t("Spell Check (Autocorrect)", "Corregir texto (Ortografía)"), systemImage: "textformat.abc.dottedunderline") }
                            Button { store.addRightWidget(kind: .screenshot) } label: { Label(L10n.t("Screenshot", "Captura de pantalla"), systemImage: "camera.fill") }
                            Button { store.addRightWidget(kind: .lock) } label: { Label(L10n.t("Lock Screen", "Bloquear pantalla"), systemImage: "lock.fill") }
                            Button { store.addRightWidget(kind: .pinnedApp) } label: { Label(L10n.t("Pinned App…", "App fija…"), systemImage: "app.badge") }
                            Button { store.addRightWidget(kind: .pinnedScript) } label: { Label(L10n.t("Pinned Script (zsh)", "Script fijo (zsh)"), systemImage: "terminal.fill") }
                        }
                        Divider()
                        Section(L10n.t("Built-in Mini-Apps", "Mini-Apps integradas")) {
                            Button { store.addRightWidget(kind: .pomodoro) } label: { Label("Pomodoro Pro", systemImage: "timer") }
                            Button { store.addRightWidget(kind: .caffeine) } label: { Label(L10n.t("Caffeine (Keep Awake)", "Cafeína (Mantener despierto)"), systemImage: "cup.and.saucer.fill") }
                            Button { store.addRightWidget(kind: .stopwatch) } label: { Label(L10n.t("Stopwatch", "Cronómetro"), systemImage: "stopwatch") }
                            Button { store.addRightWidget(kind: .clipboard) } label: { Label(L10n.t("Clipboard (picker)", "Portapapeles (selector)"), systemImage: "doc.on.clipboard") }
                            Button { store.addRightWidget(kind: .todo) } label: { Label(L10n.t("Mini To-Do", "Mini Tareas"), systemImage: "checklist") }
                            Button { store.addRightWidget(kind: .weather) } label: { Label(L10n.t("Live Weather", "Clima en vivo"), systemImage: "cloud.sun.fill") }
                        }
                        Divider()
                        Section(L10n.t("System Controls", "Controles del sistema")) {
                            Button { store.addRightWidget(kind: .mic) } label: { Label(L10n.t("Live Microphone", "Micrófono en vivo"), systemImage: "mic.fill") }
                            Button { store.addRightWidget(kind: .volume) } label: { Label(L10n.t("Volume (slider)", "Volumen (deslizador)"), systemImage: "speaker.wave.2") }
                            Button { store.addRightWidget(kind: .brightness) } label: { Label(L10n.t("Brightness (Display/Bar/Keyboard)", "Brillo (Pantalla/Barra/Teclado)"), systemImage: "sun.max") }
                            Button { store.addRightWidget(kind: .battery) } label: { Label(L10n.t("Battery %", "Batería %"), systemImage: "battery.75percent") }
                            Button { store.addRightWidget(kind: .clock) } label: { Label(L10n.t("Clock", "Reloj"), systemImage: "clock") }
                            Button { store.addRightWidget(kind: .media) } label: { Label(L10n.t("Now Playing", "Música en reproducción"), systemImage: "music.note") }
                            Button { store.addRightWidget(kind: .cpu) } label: { Label(L10n.t("CPU Monitor %", "Monitor CPU %"), systemImage: "cpu") }
                            Button { store.addRightWidget(kind: .close) } label: { Label(L10n.t("Hide bar (✕)", "Ocultar barra (✕)"), systemImage: "xmark") }
                        }
                    } label: {
                        Label(L10n.t("Add", "Agregar"), systemImage: "plus")
                    }
                    .menuStyle(.borderedButton).controlSize(.small)
                }

                List(selection: $store.selectedRightID) {
                    ForEach(store.rightWidgets) { item in
                        HStack(spacing: 8) {
                            let badgeBg: Color = item.useCustomColor
                                ? item.customColor.swiftColor
                                : (item.kind == .mic ? Color(red: 0.24, green: 0.78, blue: 0.44) : Color.secondary.opacity(0.18))
                            let badgeFg: Color = item.useCustomColor
                                ? (item.customColor.prefersDarkText ? .black : .white)
                                : (item.kind == .mic ? .white : .primary)

                            RoundedRectangle(cornerRadius: 5).fill(badgeBg)
                                .frame(width: 24, height: 24)
                                .overlay {
                                    if let data = item.customIconData, let img = NSImage(data: data) {
                                        Image(nsImage: img).resizable().aspectRatio(contentMode: .fit).frame(width: 16, height: 16).clipShape(RoundedRectangle(cornerRadius: 3))
                                    } else {
                                        Image(systemName: item.effectiveSymbol).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(badgeFg)
                                    }
                                }
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 4) {
                                    Text(item.displayTitle).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                    Text("\(Int(item.width))px")
                                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                        .padding(.horizontal, 4).background(Color.accentColor.opacity(0.15), in: Capsule())
                                }
                                Text(item.enabled
                                    ? (item.useCustomColor ? L10n.t("Custom color", "Color propio") : L10n.t("Theme color", "Color del tema"))
                                    : L10n.t("Hidden", "Oculto"))
                                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if !item.enabled {
                                Image(systemName: "eye.slash").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .opacity(item.enabled ? 1.0 : 0.48)
                        .padding(.vertical, 2)
                        .tag(item.id)
                    }
                    .onMove { src, dst in store.moveRightWidgets(from: src, to: dst) }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .clipShape(RoundedRectangle(cornerRadius: 8))

                HStack(spacing: 6) {
                    if let id = store.selectedRightID {
                        Button { store.moveRightWidget(id: id, direction: -1) } label: { Image(systemName: "arrow.up") }.controlSize(.small)
                        Button { store.moveRightWidget(id: id, direction: 1) } label: { Image(systemName: "arrow.down") }.controlSize(.small)
                        Button(role: .destructive) { store.deleteRightWidget(id: id) } label: { Image(systemName: "trash") }.controlSize(.small)
                    }
                    Spacer()
                    Button(L10n.t("Reset", "Restaurar")) { store.resetRightWidgetsDefault() }.font(.caption2).controlSize(.small)
                }
            }
            .frame(width: 235)

            if let binding = selectedBinding {
                ScrollView {
                    VStack(alignment: .leading, spacing: 11) {
                        HStack(spacing: 8) {
                            if binding.wrappedValue.kind.supportsCustomTitle {
                                TextField(L10n.t("Name", "Nombre"), text: Binding(
                                    get: { binding.customTitle.wrappedValue.isEmpty ? binding.wrappedValue.displayTitle : binding.customTitle.wrappedValue },
                                    set: { binding.customTitle.wrappedValue = $0; store.syncLiveBar() }
                                )).textFieldStyle(.roundedBorder)
                            } else {
                                Label(binding.wrappedValue.displayTitle, systemImage: binding.wrappedValue.effectiveSymbol)
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                            }

                            Toggle(L10n.t("Visible", "Visible"), isOn: Binding(
                                get: { binding.enabled.wrappedValue },
                                set: { binding.enabled.wrappedValue = $0; store.syncLiveBar() }
                            )).toggleStyle(.switch).controlSize(.small)

                            Button {
                                LiveTouchBarEngine.shared.handleRightWidgetTap(binding.wrappedValue, store: store)
                            } label: {
                                Label(L10n.t("Test", "Probar"), systemImage: "play.fill")
                            }
                            .buttonStyle(.bordered).controlSize(.small)
                        }

                        if binding.wrappedValue.kind.supportsCompactToggle {
                            Toggle(binding.wrappedValue.kind.compactToggleLabel, isOn: Binding(
                                get: { binding.iconOnly.wrappedValue },
                                set: { compact in
                                    binding.iconOnly.wrappedValue = compact
                                    if compact && binding.width.wrappedValue > 54 {
                                        binding.width.wrappedValue = (binding.wrappedValue.kind == .clock ? 46 : 38)
                                    } else if !compact && binding.width.wrappedValue < 60 {
                                        binding.width.wrappedValue = max(64, binding.wrappedValue.kind.defaultWidth)
                                    }
                                    store.syncLiveBar()
                                }
                            ))
                            .toggleStyle(.switch).controlSize(.small).font(.caption)
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(L10n.t("Exact width on Touch Bar", "Ancho exacto en Touch Bar")).font(.caption.weight(.semibold))
                                Spacer()
                                Text("\(Int(binding.width.wrappedValue)) px").font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(Color.accentColor)
                            }
                            HStack(spacing: 6) {
                                Slider(value: Binding(
                                    get: { binding.width.wrappedValue },
                                    set: { binding.width.wrappedValue = $0; store.syncLiveBar() }
                                ), in: 30...160, step: 2)
                                .id(binding.wrappedValue.id)
                                Button("36px") { binding.width.wrappedValue = 36; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                                Button("64px") { binding.width.wrappedValue = 64; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                                Button("92px") { binding.width.wrappedValue = 92; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                            }
                        }
                        .padding(9).background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

                        if binding.wrappedValue.kind == .clock {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L10n.t("Clock format", "Formato de hora")).font(.caption.weight(.semibold))
                                Picker("", selection: Binding(
                                    get: { store.clockFormat },
                                    set: { newFmt in
                                        store.clockFormat = newFmt
                                        let minNeeded = binding.iconOnly.wrappedValue ? max(46, newFmt.recommendedWidth - 16) : newFmt.recommendedWidth
                                        if binding.width.wrappedValue < minNeeded {
                                            binding.width.wrappedValue = minNeeded
                                        }
                                        store.syncLiveBar()
                                    }
                                )) {
                                    ForEach(ClockFormatOption.allCases) { f in Text(f.localizedName).tag(f) }
                                }.labelsHidden().id(store.appLanguage)
                            }
                            .padding(9).background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                        }

                        if binding.wrappedValue.kind == .pinnedApp {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L10n.t("Pinned application", "Aplicación fija")).font(.caption.weight(.semibold))
                                HStack(spacing: 8) {
                                    Picker("", selection: Binding(
                                        get: { binding.targetValue.wrappedValue },
                                        set: { val in
                                            binding.targetValue.wrappedValue = val
                                            binding.customTitle.wrappedValue = val
                                            if let png = IconHelper.appIconPNG(appNameOrPath: val) { binding.customIconData.wrappedValue = png }
                                            store.syncLiveBar()
                                        }
                                    )) {
                                        ForEach(store.installedApps, id: \.self) { app in Text(app).tag(app) }
                                    }.labelsHidden()
                                    Button(L10n.t("Choose…", "Elegir…")) { store.pickAppForRightWidget(id: binding.wrappedValue.id) }.buttonStyle(.bordered).controlSize(.small)
                                }
                            }
                            .padding(9).background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                        }

                        if store.requiresReview(ReviewableAction(binding.wrappedValue)) {
                            Button(L10n.t("Blocked · Review actions", "Bloqueada · Revisar acciones")) { store.reviewActions() }
                                .controlSize(.small)
                        }
                        if binding.wrappedValue.kind == .pinnedScript {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Script (zsh)").font(.caption.weight(.semibold))
                                TextEditor(text: Binding(get: { binding.script.wrappedValue }, set: { binding.script.wrappedValue = $0; store.scheduleSave() }))
                                    .font(.system(size: 11, design: .monospaced)).frame(height: 62).padding(4)
                                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                            }
                            .padding(9).background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Toggle(L10n.t("Custom color", "Color personalizado"), isOn: Binding(
                                    get: { binding.useCustomColor.wrappedValue },
                                    set: { binding.useCustomColor.wrappedValue = $0; store.syncLiveBar() }
                                )).toggleStyle(.switch).controlSize(.small).font(.caption.weight(.semibold))
                                Spacer()
                                if binding.useCustomColor.wrappedValue {
                                    ColorPicker(L10n.t("Custom:", "Libre:"), selection: Binding(
                                        get: { binding.customColor.wrappedValue.swiftColor },
                                        set: { binding.customColor.wrappedValue = RGBAColor.fromSwiftColor($0); store.syncLiveBar() }
                                    ), supportsOpacity: false).controlSize(.small)
                                } else {
                                    Text(L10n.t("Matches bar theme", "Sigue el tema de la barra")).font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            if binding.useCustomColor.wrappedValue {
                                StudioColorSwatchGrid(selectedColor: binding.customColor.wrappedValue) { rgb in
                                    binding.customColor.wrappedValue = rgb
                                    store.syncLiveBar()
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 6) {
                                StudioSectionLabel(text: L10n.t("CUSTOM ICON", "ÍCONO PERSONALIZADO"), symbol: "sparkles")
                                Spacer()
                                if binding.wrappedValue.kind == .pinnedApp || binding.wrappedValue.kind == .pinnedScript {
                                    Button(L10n.t("Image…", "Imagen…")) { store.pickImageIconForRightWidget(id: binding.wrappedValue.id) }.buttonStyle(.bordered).controlSize(.small)
                                }
                                if !binding.customSFSymbol.wrappedValue.isEmpty || binding.customIconBase64.wrappedValue != nil {
                                    Button(L10n.t("Default", "Por defecto")) {
                                        binding.customSFSymbol.wrappedValue = ""
                                        binding.customIconBase64.wrappedValue = nil
                                        store.syncLiveBar()
                                    }.buttonStyle(.bordered).controlSize(.small)
                                }
                            }
                            let rightSymbols: [(String, String)] = [
                                ("mic.fill", "Mic"), ("speaker.wave.2", L10n.t("Volume", "Volumen")), ("sun.max", L10n.t("Brightness", "Brillo")), ("clock", L10n.t("Clock", "Reloj")),
                                ("battery.75percent", L10n.t("Battery", "Batería")), ("music.note", L10n.t("Music", "Música")), ("cpu", "CPU"), ("timer", "Pomodoro"),
                                ("textformat.abc.dottedunderline", L10n.t("Spell Check", "Corregir")), ("camera.fill", L10n.t("Screenshot", "Captura")), ("lock.fill", L10n.t("Lock", "Bloquear")), ("xmark", L10n.t("Close", "Cerrar")),
                                ("sparkles", L10n.t("AI Spark", "Brillo IA")), ("bolt.fill", L10n.t("Quick", "Rápido")), ("gearshape", L10n.t("Settings", "Ajustes")), ("star.fill", L10n.t("Favorite", "Favorito"))
                            ]
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 6) {
                                ForEach(rightSymbols, id: \.0) { sym, label in
                                    let isSel = (binding.customIconBase64.wrappedValue == nil && binding.wrappedValue.effectiveSymbol == sym)
                                    Button {
                                        binding.customIconBase64.wrappedValue = nil
                                        binding.customSFSymbol.wrappedValue = sym
                                        store.syncLiveBar()
                                    } label: {
                                        Image(systemName: sym)
                                            .font(.system(size: 13.5, weight: isSel ? .semibold : .regular))
                                            .foregroundStyle(isSel ? Color.accentColor : Color.primary)
                                            .frame(maxWidth: .infinity, minHeight: 28)
                                            .background(isSel ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(isSel ? Color.accentColor : Color.clear, lineWidth: 1.5))
                                    }
                                    .buttonStyle(PremiumPressStyle(scale: 0.93))
                                    .help(label)
                                }
                            }
                        }
                    }
                    .padding(13)
                }
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.26), Color.black.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
                )
                .shadow(color: Color.black.opacity(0.06), radius: 8, y: 3)
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "sidebar.right").font(.title).foregroundStyle(.secondary)
                    Text(L10n.t("Select a right dock item to customize it", "Selecciona un elemento de la barra derecha para personalizarlo")).font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.top, 6)
    }
}

