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
                            Text(store.pomoIsBreak ? "Descanso" : "Enfoque")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background((store.pomoIsBreak ? Color.green : Color.red).opacity(0.15), in: Capsule())
                            Spacer()
                            Text("Hoy: \(store.miniApps.pomoCompletedToday)")
                                .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        }

                        HStack(spacing: 6) {
                            Button { store.pomoToggleStartPause() } label: {
                                Label(store.pomoRunning ? "Pausar" : "Iniciar", systemImage: store.pomoRunning ? "pause.fill" : "play.fill")
                            }.buttonStyle(.borderedProminent).tint(store.pomoIsBreak ? .green : .red).controlSize(.small)
                            Button("Reiniciar") { store.pomoReset() }.buttonStyle(.bordered).controlSize(.small)
                            Button(store.pomoIsBreak ? "Ir a Foco" : "Ir a Descanso") { store.pomoSwitchPhase() }.buttonStyle(.bordered).controlSize(.small)
                        }

                        HStack(spacing: 8) {
                            Picker("Trabajo:", selection: Binding(
                                get: { store.miniApps.pomoWorkMinutes },
                                set: { store.miniApps.pomoWorkMinutes = $0; if !store.pomoRunning && !store.pomoIsBreak { store.pomoSecondsLeft = $0 * 60 }; store.scheduleSave(); LiveTouchBarEngine.shared.refreshWidgetsUI(store: store) }
                            )) {
                                ForEach([15, 20, 25, 30, 45, 50], id: \.self) { m in Text("\(m)m").tag(m) }
                            }.controlSize(.small)

                            Picker("Descanso:", selection: Binding(
                                get: { store.miniApps.pomoBreakMinutes },
                                set: { store.miniApps.pomoBreakMinutes = $0; if !store.pomoRunning && store.pomoIsBreak { store.pomoSecondsLeft = $0 * 60 }; store.scheduleSave(); LiveTouchBarEngine.shared.refreshWidgetsUI(store: store) }
                            )) {
                                ForEach([3, 5, 10, 15], id: \.self) { m in Text("\(m)m").tag(m) }
                            }.controlSize(.small)
                        }

                        HStack(spacing: 6) {
                            Picker("Alarma:", selection: Binding(
                                get: { store.miniApps.pomoSoundName },
                                set: { store.miniApps.pomoSoundName = $0; store.scheduleSave() }
                            )) {
                                ForEach(MiniAppsConfig.soundChoices, id: \.self) { s in Text(s).tag(s) }
                            }.controlSize(.small)
                            Button { store.playSystemSound(store.miniApps.pomoSoundName) } label: {
                                Image(systemName: "speaker.wave.2.fill")
                            }.buttonStyle(.bordered).controlSize(.small).help("Probar sonido")
                            Toggle("Auto", isOn: Binding(
                                get: { store.miniApps.pomoAutoBreak },
                                set: { store.miniApps.pomoAutoBreak = $0; store.scheduleSave() }
                            )).toggleStyle(.checkbox).font(.caption2).help("Cambiar automáticamente a descanso al terminar")
                        }
                    }
                }

                // 2. Cafeína (Mantener Mac despierto)
                miniAppCard(title: "Cafeína (Despierto)", symbol: "cup.and.saucer.fill", tint: .orange, kind: .caffeine) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Circle().fill(store.caffeineActive ? Color.orange : Color.secondary.opacity(0.35)).frame(width: 9, height: 9)
                            Text(store.formattedCaffeineRemaining())
                                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            Spacer()
                            Button { store.toggleCaffeine() } label: {
                                Text(store.caffeineActive ? "Desactivar" : "Activar ☕")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(store.caffeineActive ? .orange : .accentColor)
                            .controlSize(.small)
                        }

                        Picker("Duración:", selection: Binding(
                            get: { store.miniApps.caffeineDurationMinutes },
                            set: { store.miniApps.caffeineDurationMinutes = $0; store.scheduleSave() }
                        )) {
                            Text("Sin límite").tag(0)
                            Text("30 min").tag(30)
                            Text("1 hora").tag(60)
                            Text("2 horas").tag(120)
                            Text("4 horas").tag(240)
                        }
                        .controlSize(.small)

                        Text("Evita que tu Mac apague pantalla o entre en reposo usando caffeinate nativo. Al tocar ☕ en la Touch Bar se alterna en 1 toque.")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }

                // 3. Cronómetro en vivo
                miniAppCard(title: "Cronómetro", symbol: "stopwatch", tint: .blue, kind: .stopwatch) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(store.formattedStopwatch())
                                .font(.system(size: 24, weight: .bold, design: .monospaced))
                                .foregroundStyle(store.stopwatchRunning ? .blue : .primary)
                            Spacer()
                            Button { store.stopwatchToggle() } label: {
                                Label(store.stopwatchRunning ? "Pausar" : "Iniciar", systemImage: store.stopwatchRunning ? "pause.fill" : "play.fill")
                            }.buttonStyle(.borderedProminent).tint(.blue).controlSize(.small)
                            Button("Vuelta") { store.stopwatchLap() }.buttonStyle(.bordered).controlSize(.small).disabled(store.stopwatchSeconds == 0)
                            Button("0") { store.stopwatchReset() }.buttonStyle(.bordered).controlSize(.small)
                        }
                        if store.stopwatchLaps.isEmpty {
                            Text("Mide tareas o reuniones. 1 toque en la Touch Bar inicia o pausa el cronómetro.")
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

                // 4. Clima en vivo
                miniAppCard(title: "Clima en vivo", symbol: store.weatherSymbol, tint: .cyan, kind: .weather) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: store.weatherSymbol).font(.title2).foregroundStyle(.cyan)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(store.weatherTemp)  ·  \(store.weatherLocation.isEmpty ? "Automático" : store.weatherLocation)")
                                    .font(.system(size: 13, weight: .bold))
                                Text(store.weatherCondition).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Button { store.refreshWeather(notifyStatus: true) } label: {
                                Image(systemName: "arrow.clockwise")
                            }.buttonStyle(.bordered).controlSize(.small)
                        }

                        HStack(spacing: 6) {
                            TextField("Ciudad (vacío = ubicación auto)", text: Binding(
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

                // 5. Mini Tareas
                miniAppCard(title: "Mini Tareas", symbol: "checklist", tint: .green, kind: .todo) {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            TextField("Nueva tarea prioritaria…", text: $store.newTodoText)
                                .textFieldStyle(.roundedBorder).font(.caption)
                                .onSubmit { store.addTodo() }
                            Button("Agregar") { store.addTodo() }.buttonStyle(.borderedProminent).tint(.green).controlSize(.small)
                        }

                        if store.miniApps.todos.isEmpty {
                            Text("Agrega tareas aquí: verás tu pendiente principal en la Touch Bar y podrás tacharlas con 1 toque.")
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
                                Button("Limpiar completadas") { store.clearCompletedTodos() }.font(.caption2).buttonStyle(.link)
                            }
                        }
                    }
                }

                // 6. Historial del Portapapeles
                miniAppCard(title: "Portapapeles", symbol: "doc.on.clipboard", tint: .purple, kind: .clipboard) {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Toggle("Guardar copias", isOn: Binding(
                                get: { store.miniApps.clipboardHistoryEnabled },
                                set: { store.miniApps.clipboardHistoryEnabled = $0; store.scheduleSave() }
                            )).toggleStyle(.switch).controlSize(.small).font(.caption2)
                            Spacer()
                            Button("Limpiar") { store.clearClipboardHistory() }
                                .buttonStyle(.bordered).controlSize(.small)
                                .disabled(store.clipboardHistory.isEmpty)
                        }

                        if store.clipboardHistory.isEmpty {
                            Text("Copia cualquier texto y aparecerá aquí. Al tocar 📋 en la Touch Bar eliges y pegas tus últimas 4 copias al instante.")
                                .font(.caption2).foregroundStyle(.secondary)
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(store.clipboardHistory.prefix(8)) { entry in
                                        HStack(spacing: 6) {
                                            Text(entry.text.replacingOccurrences(of: "\n", with: " "))
                                                .font(.caption2).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                            Button("Copiar") { store.copyClipboardEntry(entry.text, andPaste: false) }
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
        StudioCard(cornerRadius: 14, padding: 13, accentTint: onBar ? tint : nil) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(tint.opacity(onBar ? 0.20 : 0.10))
                            .frame(width: 26, height: 26)
                        Image(systemName: symbol)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(tint)
                    }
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

