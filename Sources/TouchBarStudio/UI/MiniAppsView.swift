// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import SwiftUI

struct MiniAppsView: View {
    @ObservedObject var store: TouchBarStore

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], alignment: .leading, spacing: 10) {
                // 1. Pomodoro Pro
                miniAppCard(title: "Pomodoro Pro", symbol: "timer", tint: .red, kind: .pomodoro) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(store.formattedPomo())
                                .font(.system(size: 24, weight: .bold, design: .monospaced))
                                .foregroundStyle(store.pomoRunning ? (store.pomoIsBreak ? .green : .red) : .primary)
                            Text(store.pomoIsBreak ? L10n.t("Break", "Descanso") : L10n.t("Focus", "Enfoque"))
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background((store.pomoIsBreak ? Color.green : Color.red).opacity(0.15), in: Capsule())
                            Spacer()
                            Text(L10n.t("Today: \(store.miniApps.pomoCompletedToday)", "Hoy: \(store.miniApps.pomoCompletedToday)"))
                                .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        }

                        HStack(spacing: 6) {
                            Button { store.pomoToggleStartPause() } label: {
                                Label(
                                    store.pomoRunning ? L10n.t("Pause", "Pausar") : L10n.t("Start", "Iniciar"),
                                    systemImage: store.pomoRunning ? "pause.fill" : "play.fill"
                                )
                            }.buttonStyle(.borderedProminent).tint(store.pomoIsBreak ? .green : .red).controlSize(.small)
                            Button(L10n.t("Reset", "Reiniciar")) { store.pomoReset() }.buttonStyle(.bordered).controlSize(.small)
                            Button(store.pomoIsBreak ? L10n.t("Focus", "Ir a Foco") : L10n.t("Break", "Ir a Descanso")) { store.pomoSwitchPhase() }.buttonStyle(.bordered).controlSize(.small)
                        }

                        HStack(spacing: 8) {
                            Picker(L10n.t("Work:", "Trabajo:"), selection: Binding(
                                get: { store.miniApps.pomoWorkMinutes },
                                set: { store.miniApps.pomoWorkMinutes = $0; if !store.pomoRunning && !store.pomoIsBreak { store.pomoSecondsLeft = $0 * 60 }; store.scheduleSave(); LiveTouchBarEngine.shared.refreshWidgetsUI(store: store) }
                            )) {
                                ForEach([15, 20, 25, 30, 45, 50], id: \.self) { m in Text("\(m)m").tag(m) }
                            }.controlSize(.small).id(store.appLanguage)

                            Picker(L10n.t("Break:", "Descanso:"), selection: Binding(
                                get: { store.miniApps.pomoBreakMinutes },
                                set: { store.miniApps.pomoBreakMinutes = $0; if !store.pomoRunning && store.pomoIsBreak { store.pomoSecondsLeft = $0 * 60 }; store.scheduleSave(); LiveTouchBarEngine.shared.refreshWidgetsUI(store: store) }
                            )) {
                                ForEach([3, 5, 10, 15], id: \.self) { m in Text("\(m)m").tag(m) }
                            }.controlSize(.small).id(store.appLanguage)
                        }

                        HStack(spacing: 6) {
                            Picker(L10n.t("Sound:", "Alarma:"), selection: Binding(
                                get: { store.miniApps.pomoSoundName },
                                set: { store.miniApps.pomoSoundName = $0; store.scheduleSave() }
                            )) {
                                ForEach(MiniAppsConfig.soundChoices, id: \.self) { s in Text(MiniAppsConfig.soundDisplayName(s)).tag(s) }
                            }.controlSize(.small).id(store.appLanguage)
                            Button { store.playSystemSound(store.miniApps.pomoSoundName) } label: {
                                Image(systemName: "speaker.wave.2.fill")
                            }.buttonStyle(.bordered).controlSize(.small).help(L10n.t("Test sound", "Probar sonido"))
                            Toggle("Auto", isOn: Binding(
                                get: { store.miniApps.pomoAutoBreak },
                                set: { store.miniApps.pomoAutoBreak = $0; store.scheduleSave() }
                            )).toggleStyle(.checkbox).font(.caption2).help(L10n.t("Automatically switch to break when finished", "Cambiar automáticamente a descanso al terminar"))
                        }
                    }
                }

                // 2. Caffeine (Keep Mac Awake)
                miniAppCard(title: L10n.t("Caffeine (Keep Awake)", "Cafeína (Despierto)"), symbol: "cup.and.saucer.fill", tint: .orange, kind: .caffeine) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Circle().fill(store.caffeineActive ? Color.orange : Color.secondary.opacity(0.35)).frame(width: 9, height: 9)
                            Text(store.formattedCaffeineRemaining())
                                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            Spacer()
                            Button { store.toggleCaffeine() } label: {
                                Text(store.caffeineActive ? L10n.t("Disable", "Desactivar") : L10n.t("Enable ☕", "Activar ☕"))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(store.caffeineActive ? .orange : .accentColor)
                            .controlSize(.small)
                        }

                        Picker(L10n.t("Duration:", "Duración:"), selection: Binding(
                            get: { store.miniApps.caffeineDurationMinutes },
                            set: { store.miniApps.caffeineDurationMinutes = $0; store.scheduleSave() }
                        )) {
                            Text(L10n.t("Indefinite", "Sin límite")).tag(0)
                            Text("30 min").tag(30)
                            Text(L10n.t("1 hour", "1 hora")).tag(60)
                            Text(L10n.t("2 hours", "2 horas")).tag(120)
                            Text(L10n.t("4 hours", "4 horas")).tag(240)
                        }
                        .controlSize(.small).id(store.appLanguage)

                        Text(L10n.t("Prevents display sleep using native caffeinate. Tap ☕ on the Touch Bar to toggle in 1 tap.", "Evita que tu Mac apague pantalla o entre en reposo usando caffeinate nativo. Al tocar ☕ en la Touch Bar se alterna en 1 toque."))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }

                // 3. Live Stopwatch
                miniAppCard(title: L10n.t("Stopwatch", "Cronómetro"), symbol: "stopwatch", tint: .blue, kind: .stopwatch) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(store.formattedStopwatch())
                                .font(.system(size: 24, weight: .bold, design: .monospaced))
                                .foregroundStyle(store.stopwatchRunning ? .blue : .primary)
                            Spacer()
                            Button { store.stopwatchToggle() } label: {
                                Label(
                                    store.stopwatchRunning ? L10n.t("Pause", "Pausar") : L10n.t("Start", "Iniciar"),
                                    systemImage: store.stopwatchRunning ? "pause.fill" : "play.fill"
                                )
                            }.buttonStyle(.borderedProminent).tint(.blue).controlSize(.small)
                            Button(L10n.t("Lap", "Vuelta")) { store.stopwatchLap() }.buttonStyle(.bordered).controlSize(.small).disabled(store.stopwatchSeconds == 0)
                            Button("0") { store.stopwatchReset() }.buttonStyle(.bordered).controlSize(.small)
                        }
                        if store.stopwatchLaps.isEmpty {
                            Text(L10n.t("Time tasks or meetings. 1 tap on the Touch Bar starts or pauses the stopwatch.", "Mide tareas o reuniones. 1 toque en la Touch Bar inicia o pausa el cronómetro."))
                                .font(.caption2).foregroundStyle(.secondary)
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 2) {
                                    ForEach(store.stopwatchLaps, id: \.self) { lap in
                                        Text(lap).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                                    }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.frame(height: 52)
                        }
                    }
                }

                // 4. Live Weather
                miniAppCard(title: L10n.t("Live Weather", "Clima en vivo"), symbol: store.weatherSymbol, tint: .cyan, kind: .weather) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: store.weatherSymbol).font(.title2).foregroundStyle(.cyan)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(store.weatherTemp)  ·  \(store.weatherLocation.isEmpty ? L10n.t("Auto", "Automático") : store.weatherLocation)")
                                    .font(.system(size: 13, weight: .bold))
                                Text(store.weatherCondition).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Button { store.refreshWeather(notifyStatus: true) } label: {
                                Image(systemName: "arrow.clockwise")
                            }.buttonStyle(.bordered).controlSize(.small)
                        }

                        HStack(spacing: 6) {
                            TextField(L10n.t("City (empty = auto location)", "Ciudad (vacío = ubicación auto)"), text: Binding(
                                get: { store.miniApps.weatherCity },
                                set: { store.miniApps.weatherCity = $0; store.scheduleSave() }
                            ))
                            .textFieldStyle(.roundedBorder).font(.caption)
                            .onSubmit { store.refreshWeather(notifyStatus: true) }

                            Toggle("°F", isOn: Binding(
                                get: { store.miniApps.weatherUseFahrenheit },
                                set: { store.miniApps.weatherUseFahrenheit = $0; store.scheduleSave(); store.refreshWeather() }
                            )).toggleStyle(.switch).controlSize(.small).font(.caption2)
                        }
                    }
                }

                // 5. Mini To-Do
                miniAppCard(title: L10n.t("Mini To-Do", "Mini Tareas"), symbol: "checklist", tint: .green, kind: .todo) {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            TextField(L10n.t("New priority task…", "Nueva tarea prioritaria…"), text: $store.newTodoText)
                                .textFieldStyle(.roundedBorder).font(.caption)
                                .onSubmit { store.addTodo() }
                            Button(L10n.t("Add", "Agregar")) { store.addTodo() }.buttonStyle(.borderedProminent).tint(.green).controlSize(.small)
                        }

                        if store.miniApps.todos.isEmpty {
                            Text(L10n.t("Add tasks here: your top item appears on the Touch Bar and can be checked off in 1 tap.", "Agrega tareas aquí: verás tu pendiente principal en la Touch Bar y podrás tacharlas con 1 toque."))
                                .font(.caption2).foregroundStyle(.secondary)
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(store.miniApps.todos) { t in
                                        HStack(spacing: 6) {
                                            Button { store.toggleTodo(id: t.id) } label: {
                                                Image(systemName: t.done ? "checkmark.circle.fill" : "circle")
                                                    .foregroundStyle(t.done ? .green : .secondary)
                                            }.buttonStyle(.plain)
                                            Text(t.title).font(.caption).strikethrough(t.done).foregroundStyle(t.done ? .secondary : .primary).lineLimit(1)
                                            Spacer()
                                            Button { store.deleteTodo(id: t.id) } label: {
                                                Image(systemName: "xmark").font(.caption2).foregroundStyle(.secondary)
                                            }.buttonStyle(.plain)
                                        }
                                    }
                                }
                            }.frame(height: 82)
                            if store.miniApps.todos.contains(where: { $0.done }) {
                                Button(L10n.t("Clear completed", "Limpiar completadas")) { store.clearCompletedTodos() }.font(.caption2).buttonStyle(.link)
                            }
                        }
                    }
                }

                // 6. Clipboard History
                miniAppCard(title: L10n.t("Clipboard", "Portapapeles"), symbol: "doc.on.clipboard", tint: .purple, kind: .clipboard) {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Toggle(L10n.t("Save history", "Guardar copias"), isOn: Binding(
                                get: { store.clipboard.enabled },
                                set: { store.setClipboardConsent($0) }
                            )).toggleStyle(.switch).controlSize(.small).font(.caption2)
                            Spacer()
                            Button(L10n.t("Clear", "Limpiar")) { store.clearClipboardHistory() }
                                .buttonStyle(.bordered).controlSize(.small)
                                .disabled(store.clipboardHistory.isEmpty)
                        }

                        Text(L10n.t("New copies stay in memory. Unmarked secrets may be included.", "Las nuevas copias quedan en memoria. Pueden incluir datos sensibles sin marcar."))
                            .font(.caption2).foregroundStyle(.secondary)
                        if !store.clipboard.enabled {
                            Text(L10n.t("History off", "Historial desactivado")).font(.caption2)
                        } else if store.clipboardHistory.isEmpty {
                            Text(L10n.t("Copy any text and it appears here. Tap 📋 on the Touch Bar to pick and paste your last 4 clips.", "Copia cualquier texto y aparecerá aquí. Al tocar 📋 en la Touch Bar eliges y pegas tus últimas 4 copias al instante."))
                                .font(.caption2).foregroundStyle(.secondary)
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(store.clipboardHistory.prefix(8)) { entry in
                                        HStack(spacing: 6) {
                                            Text(entry.text.replacingOccurrences(of: "\n", with: " "))
                                                .font(.caption2).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                            Button(L10n.t("Copy", "Copiar")) { store.copyClipboardEntry(entry.id, andPaste: false) }
                                                .buttonStyle(.bordered).controlSize(.mini)
                                        }
                                    }
                                }
                            }.frame(height: 86)
                        }
                    }
                }
            }
            .padding(.top, 6)
        }
    }

    @ViewBuilder
    private func miniAppCard<Content: View>(
        title: String,
        symbol: String,
        tint: Color,
        kind: RightWidgetKind,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let onBar = store.isRightWidgetEnabled(kind)
        let jewelPair: (Color, Color) = {
            switch kind {
            case .pomodoro:  return (Color(red: 1.00, green: 0.44, blue: 0.56), Color(red: 0.90, green: 0.16, blue: 0.36))
            case .caffeine:  return (Color(red: 1.00, green: 0.78, blue: 0.32), Color(red: 0.96, green: 0.48, blue: 0.12))
            case .stopwatch: return (Color(red: 0.34, green: 0.78, blue: 1.00), Color(red: 0.14, green: 0.44, blue: 0.98))
            case .weather:   return (Color(red: 0.28, green: 0.88, blue: 1.00), Color(red: 0.08, green: 0.58, blue: 0.92))
            case .todo:      return (Color(red: 0.28, green: 0.92, blue: 0.68), Color(red: 0.08, green: 0.68, blue: 0.46))
            case .clipboard: return (Color(red: 0.78, green: 0.52, blue: 1.00), Color(red: 0.48, green: 0.24, blue: 0.94))
            default:         return (tint.opacity(0.9), tint)
            }
        }()
        StudioCard(cornerRadius: 15, padding: 13, accentTint: onBar ? jewelPair.1 : nil) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 9) {
                    StudioJewelIcon(
                        symbol: symbol,
                        topColor: jewelPair.0,
                        bottomColor: jewelPair.1,
                        size: 28,
                        active: onBar
                    )
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .tracking(-0.15)
                    Spacer()
                    Toggle("Touch Bar", isOn: Binding(
                        get: { store.isRightWidgetEnabled(kind) },
                        set: { store.setRightWidgetEnabled(kind, $0) }
                    ))
                    .toggleStyle(.switch).controlSize(.mini)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                }
                Divider().opacity(0.5)
                content()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

