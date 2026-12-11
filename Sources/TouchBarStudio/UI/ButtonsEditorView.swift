// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import SwiftUI
import AppKit

struct ButtonsEditorView: View {
    @ObservedObject var store: TouchBarStore

    var selectedBinding: Binding<StudioButtonItem>? {
        guard store.profiles.indices.contains(store.activeProfileIndex),
              let id = store.selectedID,
              let idx = store.profiles[store.activeProfileIndex].buttons.firstIndex(where: { $0.id == id }) else { return nil }
        return $store.profiles[store.activeProfileIndex].buttons[idx]
    }

    var activeProfileBinding: Binding<TouchBarProfile>? {
        guard store.profiles.indices.contains(store.activeProfileIndex) else { return nil }
        return $store.profiles[store.activeProfileIndex]
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    if let prof = store.activeProfile {
                        let pCol = prof.resolvedPillColor(barTheme: store.barTheme)
                        Button {
                            store.isEditingProfile.toggle()
                        } label: {
                            HStack(spacing: 5) {
                                RoundedRectangle(cornerRadius: 5).fill(pCol.swiftColor)
                                    .frame(width: 22, height: 22)
                                    .overlay {
                                        if let data = prof.customIconData, let img = NSImage(data: data) {
                                            Image(nsImage: img).resizable().aspectRatio(contentMode: .fit).frame(width: 15, height: 15).clipShape(RoundedRectangle(cornerRadius: 3))
                                        } else {
                                            Image(systemName: prof.sfSymbol).font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(pCol.prefersDarkText ? .black : .white)
                                        }
                                    }
                                Text(prof.name).font(.caption.weight(.semibold)).lineLimit(1)
                                Spacer(minLength: 2)
                                Image(systemName: "paintbrush.fill").font(.system(size: 10)).foregroundStyle(store.isEditingProfile ? Color.accentColor : .secondary)
                            }
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(store.isEditingProfile ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(store.isEditingProfile ? Color.accentColor : Color.clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .help("Personalizar nombre, ícono, color y ancho de este perfil")
                    }
                    Menu {
                        if store.installedApps.contains("Claude") {
                            Button("Claude (44px)") { store.isEditingProfile = false; store.addAppButton(appName: "Claude", compact: true) }
                        }
                        if store.installedApps.contains("Antigravity") {
                            Button("Antigravity (44px)") { store.isEditingProfile = false; store.addAppButton(appName: "Antigravity", compact: true) }
                        }
                        Button { store.isEditingProfile = false; store.addAutocorrectButton() } label: { Label("Corregir texto (Ortografía)", systemImage: "textformat.abc.dottedunderline") }
                        Divider()
                        Button { store.isEditingProfile = false; store.addShortcut(kind: .app) } label: { Label("Aplicación", systemImage: "app.badge") }
                        Button { store.isEditingProfile = false; store.addShortcut(kind: .fileOrFolder) } label: { Label("Carpeta / Archivo", systemImage: "folder") }
                        Button { store.isEditingProfile = false; store.addShortcut(kind: .webURL) } label: { Label("Página Web", systemImage: "globe") }
                        Button { store.isEditingProfile = false; store.addShortcut(kind: .windowAction) } label: { Label("Gestión de Ventana", systemImage: "macwindow.on.rectangle") }
                        Button { store.isEditingProfile = false; store.addShortcut(kind: .hotkey) } label: { Label("Atajo de Teclado", systemImage: "keyboard") }
                        Button { store.isEditingProfile = false; store.addShortcut(kind: .macShortcut) } label: { Label("Atajo de macOS", systemImage: "bolt.fill") }
                        Button { store.isEditingProfile = false; store.addShortcut(kind: .customScript) } label: { Label("Script (zsh)", systemImage: "terminal") }
                    } label: {
                        Label("Nuevo", systemImage: "plus")
                    }
                    .menuStyle(.borderedButton).controlSize(.small)
                }

                List(selection: Binding(
                    get: { store.isEditingProfile ? nil : store.selectedID },
                    set: { newVal in
                        store.selectedID = newVal
                        if newVal != nil { store.isEditingProfile = false }
                    }
                )) {
                    ForEach(store.currentButtons) { item in
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 5).fill(item.color.swiftColor)
                                .frame(width: 24, height: 24).overlay(IconBadgeView(item: item, size: 16))
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 4) {
                                    Text(item.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                    Text("\(Int(item.width))px")
                                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                        .padding(.horizontal, 4).background(Color.accentColor.opacity(0.15), in: Capsule())
                                }
                                Text(item.iconOnly ? "Solo ícono" : item.kind.label)
                                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 2)
                        .tag(item.id)
                    }
                    .onMove { src, dst in store.moveButtons(from: src, to: dst) }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .clipShape(RoundedRectangle(cornerRadius: 8))

                HStack(spacing: 6) {
                    if let id = store.selectedID {
                        Button { store.moveButton(id: id, direction: -1) } label: { Image(systemName: "arrow.up") }.controlSize(.small)
                        Button { store.moveButton(id: id, direction: 1) } label: { Image(systemName: "arrow.down") }.controlSize(.small)
                        Button(role: .destructive) { store.deleteButton(id: id) } label: { Image(systemName: "trash") }.controlSize(.small)
                    }
                    Spacer()
                    if store.profiles.count > 1 {
                        Button(role: .destructive) { store.confirmDeleteActiveProfile() } label: { Text("Borrar perfil").font(.caption2) }
                            .controlSize(.small)
                    }
                }
            }
            .frame(width: 230)

            if store.isEditingProfile, let pBinding = activeProfileBinding {
                ProfileInspectorView(store: store, profile: pBinding)
            } else if let binding = selectedBinding {
                ScrollView {
                    VStack(alignment: .leading, spacing: 11) {
                        HStack(spacing: 8) {
                            TextField("Nombre", text: Binding(
                                get: { binding.title.wrappedValue },
                                set: { binding.title.wrappedValue = $0; store.syncLiveBar() }
                            )).textFieldStyle(.roundedBorder)

                            Toggle("Solo ícono", isOn: Binding(
                                get: { binding.iconOnly.wrappedValue },
                                set: { isCompact in
                                    binding.iconOnly.wrappedValue = isCompact
                                    if isCompact && binding.width.wrappedValue > 64 { binding.width.wrappedValue = 44 }
                                    else if !isCompact && binding.width.wrappedValue < 70 { binding.width.wrappedValue = 96 }
                                    store.syncLiveBar()
                                }
                            )).toggleStyle(.switch).controlSize(.small)

                            Toggle("Visible", isOn: Binding(
                                get: { binding.enabled.wrappedValue },
                                set: { binding.enabled.wrappedValue = $0; store.syncLiveBar() }
                            )).toggleStyle(.switch).controlSize(.small)

                            Button { store.executeButton(binding.wrappedValue) } label: { Label("Probar", systemImage: "play.fill") }
                                .buttonStyle(.bordered).controlSize(.small)
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("Ancho exacto en Touch Bar").font(.caption.weight(.semibold))
                                Spacer()
                                Text("\(Int(binding.width.wrappedValue)) px").font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(Color.accentColor)
                            }
                            HStack(spacing: 6) {
                                Slider(value: Binding(
                                    get: { binding.width.wrappedValue },
                                    set: { binding.width.wrappedValue = $0; store.syncLiveBar() }
                                ), in: 34...180, step: 2)
                                .id(binding.wrappedValue.id)
                                Button("44px") { binding.iconOnly.wrappedValue = true; binding.width.wrappedValue = 44; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                                Button("92px") { binding.iconOnly.wrappedValue = false; binding.width.wrappedValue = 92; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                                Button("136px") { binding.iconOnly.wrappedValue = false; binding.width.wrappedValue = 136; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                            }
                        }
                        .padding(9).background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Tipo de acción:").font(.caption.weight(.semibold))
                                Picker("", selection: Binding(
                                    get: { binding.kind.wrappedValue },
                                    set: { newKind in
                                        binding.kind.wrappedValue = newKind
                                        if newKind != .customScript {
                                            var copy = binding.wrappedValue; copy.rebuildScriptFromShortcut(); binding.wrappedValue = copy
                                        }
                                        store.syncLiveBar()
                                    }
                                )) {
                                    ForEach(ShortcutKind.allCases) { k in Text(k.label).tag(k) }
                                }
                                .labelsHidden().frame(maxWidth: 230)
                                Spacer()
                            }
                            ShortcutConfigEditor(store: store, binding: binding)
                        }
                        .padding(9).background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))

                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                StudioSectionLabel(text: "COLOR DE LA TECLA", symbol: "paintpalette.fill")
                                Spacer()
                                ColorPicker("Libre:", selection: Binding(
                                    get: { binding.color.wrappedValue.swiftColor },
                                    set: { binding.color.wrappedValue = RGBAColor.fromSwiftColor($0); store.syncLiveBar() }
                                ), supportsOpacity: false).controlSize(.small)
                            }
                            StudioColorSwatchGrid(selectedColor: binding.color.wrappedValue) { rgb in
                                binding.color.wrappedValue = rgb
                                store.syncLiveBar()
                            }
                        }

                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 6) {
                                StudioSectionLabel(text: "ÍCONO", symbol: "sparkles")
                                Spacer()
                                Button("App…") { store.pickAppIconOnly(for: binding.wrappedValue.id) }.buttonStyle(.bordered).controlSize(.small)
                                Button("Imagen…") { store.pickCustomImageIcon(for: binding.wrappedValue.id) }.buttonStyle(.bordered).controlSize(.small)
                                if binding.customIconBase64.wrappedValue != nil {
                                    Button("Símbolo") { binding.customIconBase64.wrappedValue = nil; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                                }
                            }
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 6) {
                                ForEach(IconHelper.sfChoices, id: \.0) { sym, label in
                                    let isSel = (binding.customIconBase64.wrappedValue == nil && binding.sfSymbol.wrappedValue == sym)
                                    Button {
                                        binding.customIconBase64.wrappedValue = nil; binding.sfSymbol.wrappedValue = sym; store.syncLiveBar()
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
                    Image(systemName: "plus.circle").font(.title).foregroundStyle(.secondary)
                    Text("Pulsa «Nuevo» para agregar un botón a este perfil").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.top, 6)
    }
}

struct ProfileInspectorView: View {
    @ObservedObject var store: TouchBarStore
    @Binding var profile: TouchBarProfile

    private let profileSymbols: [(String, String)] = [
        ("sparkles", "Principal"), ("video.fill", "Reuniones"), ("macwindow.on.rectangle", "Ventanas"), ("briefcase.fill", "Trabajo"),
        ("laptopcomputer", "Dev"), ("gamecontroller.fill", "Juegos"), ("music.note", "Música"), ("paintbrush.fill", "Diseño"),
        ("hammer.fill", "Herramientas"), ("terminal.fill", "Terminal"), ("book.fill", "Lectura"), ("graduationcap.fill", "Estudio"),
        ("house.fill", "Inicio"), ("bolt.fill", "Rápido"), ("star.fill", "Favorito"), ("flame.fill", "Foco"),
        ("heart.fill", "Personal"), ("globe", "Web"), ("brain.head.profile", "IA"), ("waveform", "Audio"),
        ("camera.fill", "Media"), ("folder.fill", "Archivos"), ("gearshape.fill", "Sistema"), ("square.stack.3d.up", "Perfil")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 8) {
                    Text("Perfil:").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    TextField("Nombre del perfil", text: Binding(
                        get: { profile.name },
                        set: { profile.name = $0; store.syncLiveBar() }
                    )).textFieldStyle(.roundedBorder)

                    Toggle("Solo ícono", isOn: Binding(
                        get: { profile.effectiveIconOnly },
                        set: { compact in
                            profile.iconOnly = compact
                            if compact && profile.effectiveWidth > 54 { profile.width = 40 }
                            else if !compact && profile.effectiveWidth < 68 { profile.width = 86 }
                            store.syncLiveBar()
                        }
                    )).toggleStyle(.switch).controlSize(.small)

                    Toggle("Mostrar", isOn: Binding(
                        get: { store.showProfileSwitcher },
                        set: { store.showProfileSwitcher = $0; store.syncLiveBar(forceRePresent: true) }
                    )).toggleStyle(.switch).controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("Ancho del botón de perfil en Touch Bar").font(.caption.weight(.semibold))
                        Spacer()
                        Text("\(Int(profile.effectiveWidth)) px").font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(Color.accentColor)
                    }
                    HStack(spacing: 6) {
                        Slider(value: Binding(
                            get: { profile.effectiveWidth },
                            set: { profile.width = $0; store.syncLiveBar() }
                        ), in: 34...160, step: 2)
                        .id(profile.id)
                        Button("40px") { profile.iconOnly = true; profile.width = 40; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                        Button("86px") { profile.iconOnly = false; profile.width = 86; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                        Button("116px") { profile.iconOnly = false; profile.width = 116; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                    }
                }
                .padding(9).background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Toggle("Color personalizado del perfil", isOn: Binding(
                            get: { profile.effectiveUseCustomColor },
                            set: { enabled in
                                profile.useCustomColor = enabled
                                if enabled && profile.color == nil { profile.color = RGBAColor(r: 0.39, g: 0.76, b: 1.0) }
                                store.syncLiveBar()
                            }
                        )).toggleStyle(.switch).controlSize(.small).font(.caption.weight(.semibold))
                        Spacer()
                        if profile.effectiveUseCustomColor {
                            ColorPicker("Libre:", selection: Binding(
                                get: { profile.effectiveColor.swiftColor },
                                set: { profile.color = RGBAColor.fromSwiftColor($0); store.syncLiveBar() }
                            ), supportsOpacity: false).controlSize(.small)
                        } else {
                            Text("Usa el color del tema").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    if profile.effectiveUseCustomColor {
                        StudioColorSwatchGrid(selectedColor: profile.effectiveColor) { rgb in
                            profile.color = rgb
                            store.syncLiveBar()
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        StudioSectionLabel(text: "ÍCONO DEL PERFIL", symbol: "sparkles")
                        Spacer()
                        Button("App…") { store.pickProfileAppIcon() }.buttonStyle(.bordered).controlSize(.small)
                        Button("Imagen…") { store.pickProfileImageIcon() }.buttonStyle(.bordered).controlSize(.small)
                        if profile.customIconBase64 != nil {
                            Button("Símbolo") { profile.customIconBase64 = nil; store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                        }
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 6) {
                        ForEach(profileSymbols, id: \.0) { sym, label in
                            let isSel = (profile.customIconBase64 == nil && profile.sfSymbol == sym)
                            Button {
                                profile.customIconBase64 = nil
                                profile.sfSymbol = sym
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

                HStack(spacing: 8) {
                    Button { store.moveActiveProfile(direction: -1) } label: { Label("Mover izq.", systemImage: "arrow.left") }
                        .buttonStyle(.bordered).controlSize(.small)
                        .disabled(store.activeProfileIndex <= 0)
                    Button { store.moveActiveProfile(direction: 1) } label: { Label("Mover der.", systemImage: "arrow.right") }
                        .buttonStyle(.bordered).controlSize(.small)
                        .disabled(store.activeProfileIndex >= store.profiles.count - 1)
                    Button { store.duplicateActiveProfile() } label: { Label("Duplicar", systemImage: "plus.square.on.square") }
                        .buttonStyle(.bordered).controlSize(.small)
                    Spacer()
                    if store.profiles.count > 1 {
                        Button(role: .destructive) { store.confirmDeleteActiveProfile() } label: { Label("Borrar perfil", systemImage: "trash") }
                            .buttonStyle(.bordered).controlSize(.small)
                    }
                }
                .padding(.top, 2)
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
    }
}

struct ShortcutConfigEditor: View {
    @ObservedObject var store: TouchBarStore
    @Binding var binding: StudioButtonItem

    var body: some View {
        switch binding.kind {
        case .app:
            HStack(spacing: 8) {
                Picker("", selection: Binding(
                    get: { binding.targetValue },
                    set: { val in
                        binding.targetValue = val; binding.title = val
                        if let png = IconHelper.appIconPNG(appNameOrPath: val) { binding.customIconData = png }
                        binding.rebuildScriptFromShortcut(); store.syncLiveBar()
                    }
                )) {
                    if !store.installedApps.contains(binding.targetValue) && !binding.targetValue.isEmpty { Text(binding.targetValue).tag(binding.targetValue) }
                    ForEach(store.installedApps, id: \.self) { app in Text(app).tag(app) }
                }.labelsHidden()
                Button("Elegir…") { store.pickFileOrApp(for: binding.id, appsOnly: true) }.buttonStyle(.bordered).controlSize(.small)
            }
        case .fileOrFolder:
            HStack(spacing: 8) {
                TextField("Ruta", text: Binding(get: { binding.targetValue }, set: { binding.targetValue = $0; binding.rebuildScriptFromShortcut(); store.scheduleSave() })).textFieldStyle(.roundedBorder)
                Button("Elegir…") { store.pickFileOrApp(for: binding.id, appsOnly: false) }.buttonStyle(.bordered).controlSize(.small)
            }
        case .webURL:
            HStack(spacing: 6) {
                TextField("https://...", text: Binding(get: { binding.targetValue }, set: { binding.targetValue = $0; binding.rebuildScriptFromShortcut(); store.scheduleSave() })).textFieldStyle(.roundedBorder)
                ForEach([("YouTube", "https://youtube.com"), ("Gmail", "https://mail.google.com"), ("GitHub", "https://github.com")], id: \.0) { lbl, u in
                    Button(lbl) { binding.targetValue = u; binding.title = lbl; binding.rebuildScriptFromShortcut(); store.syncLiveBar() }.buttonStyle(.bordered).controlSize(.small)
                }
            }
        case .windowAction:
            Picker("", selection: Binding(
                get: { WindowSnapAction(rawValue: binding.targetValue) ?? .leftHalf },
                set: { snap in
                    binding.targetValue = snap.rawValue; binding.title = snap.label; binding.sfSymbol = snap.sfSymbol
                    binding.customIconBase64 = nil; binding.rebuildScriptFromShortcut(); store.syncLiveBar()
                }
            )) {
                ForEach(WindowSnapAction.allCases) { s in Label(s.label, systemImage: s.sfSymbol).tag(s) }
            }.labelsHidden()
        case .hotkey:
            HStack(spacing: 8) {
                Toggle("⌘", isOn: Binding(get: { binding.hotkeyCmd }, set: { binding.hotkeyCmd = $0; binding.rebuildScriptFromShortcut(); store.scheduleSave() }))
                Toggle("⇧", isOn: Binding(get: { binding.hotkeyShift }, set: { binding.hotkeyShift = $0; binding.rebuildScriptFromShortcut(); store.scheduleSave() }))
                Toggle("⌥", isOn: Binding(get: { binding.hotkeyOpt }, set: { binding.hotkeyOpt = $0; binding.rebuildScriptFromShortcut(); store.scheduleSave() }))
                Toggle("⌃", isOn: Binding(get: { binding.hotkeyCtrl }, set: { binding.hotkeyCtrl = $0; binding.rebuildScriptFromShortcut(); store.scheduleSave() }))
                TextField("Tecla", text: Binding(get: { binding.hotkeyKey }, set: { binding.hotkeyKey = $0; binding.rebuildScriptFromShortcut(); store.scheduleSave() })).textFieldStyle(.roundedBorder).frame(width: 72)
            }
        case .macShortcut:
            Picker("", selection: Binding(
                get: { binding.targetValue },
                set: { val in binding.targetValue = val; binding.title = val; binding.rebuildScriptFromShortcut(); store.syncLiveBar() }
            )) {
                ForEach(store.macShortcuts, id: \.self) { sc in Text(sc).tag(sc) }
            }.labelsHidden()
        case .customScript:
            TextEditor(text: Binding(get: { binding.script }, set: { binding.script = $0; store.scheduleSave() }))
                .font(.system(size: 11, design: .monospaced)).frame(height: 68).padding(4)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
        }
    }
}

