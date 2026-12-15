// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit

@MainActor
final class ImportReview: ObservableObject {
    @Published var selection: Set<UUID> = []
    let items: [ReviewableAction]

    init(items: [ReviewableAction]) { self.items = items }

    /// nil cancels the operation. An empty selection installs only blocked actions.
    func present(importing: Bool) -> [ReviewableAction]? {
        let alert = NSAlert()
        alert.messageText = importing
            ? L10n.t("Replace your configuration?", "¿Reemplazar tu configuración?")
            : L10n.t("Review actions", "Revisar acciones")
        if items.isEmpty {
            alert.informativeText = L10n.t("No scripts or shortcuts to review.", "No hay scripts ni atajos para revisar.")
            guard importing else { alert.runModal(); return nil }
            alert.addButton(withTitle: L10n.t("Cancel", "Cancelar"))
            alert.addButton(withTitle: L10n.t("Replace", "Reemplazar"))
            return alert.runModal() == .alertSecondButtonReturn ? [] : nil
        }
        alert.informativeText = L10n.t(
            "Scripts and shortcuts run with your permissions when tapped. Review the full text and select only actions you trust. Nothing runs during review.",
            "Los scripts y atajos se ejecutan con tus permisos al pulsarlos. Revisa el texto completo y marca solo las acciones de confianza. Durante la revisión no se ejecuta nada.")
        let view = NSHostingView(rootView: ActionList(review: self))
        view.frame.size = NSSize(width: 510, height: 310)
        alert.accessoryView = view
        if importing { alert.addButton(withTitle: L10n.t("Import blocked", "Importar bloqueadas")) }
        alert.addButton(withTitle: L10n.t("Cancel", "Cancelar")).keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: L10n.t("Allow selected", "Autorizar seleccionadas"))
        let result = alert.runModal()
        if importing && result == .alertFirstButtonReturn { return [] }
        guard result == (importing ? .alertThirdButtonReturn : .alertSecondButtonReturn) else { return nil }
        return items.filter { selection.contains($0.id) }
    }
}

private struct ActionList: View {
    @ObservedObject var review: ImportReview
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(review.items) { item in
                    Toggle(isOn: Binding(get: { review.selection.contains(item.id) }, set: { enabled in
                        if enabled { review.selection.insert(item.id) } else { review.selection.remove(item.id) }
                    })) {
                        Text(verbatim: item.label).font(.headline)
                    }.toggleStyle(.checkbox)
                    Text(item.kind == .shortcut ? L10n.t("macOS Shortcut", "Atajo de macOS") : "zsh").foregroundStyle(.secondary)
                    Text(verbatim: item.content).font(.system(.body, design: .monospaced))
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    Divider()
                }
            }.padding(8)
        }.frame(width: 510, height: 310)
    }
}
