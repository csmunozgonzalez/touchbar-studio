// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import CryptoKit

struct ReviewableAction: Identifiable {
    enum Kind: String { case script, pinnedScript, shortcut }
    let id: UUID
    let kind: Kind
    let label: String
    let content: String

    init?(_ item: StudioButtonItem, profile: String) {
        switch item.kind {
        case .customScript:
            guard !["#builtin:autocorrect", "#builtin:lock", "#builtin:copyip"].contains(item.script) else { return nil }
            kind = .script
            content = item.script
        case .macShortcut:
            kind = .shortcut
            content = item.targetValue
        default: return nil
        }
        id = item.id
        label = profile + " / " + item.title
    }

    init?(_ widget: RightWidgetItem) {
        guard widget.kind == .pinnedScript else { return nil }
        id = widget.id
        kind = .pinnedScript
        label = L10n.t("Right dock", "Panel derecho") + " / " + widget.displayTitle
        content = widget.script
    }

    static func list(_ config: StudioConfigV3) -> [Self] {
        config.profiles.flatMap { profile in
            profile.buttons.compactMap { Self($0, profile: profile.name) }
        } + (config.rightWidgets ?? []).compactMap { Self($0) }
    }

    func fingerprint(in scope: UUID) -> String {
        let bytes = Data((scope.uuidString + id.uuidString + kind.rawValue + "\0" + content).utf8)
        return Data(SHA256.hash(data: bytes)).base64EncodedString()
    }
}

final class ActionExecutor {
    enum Result { case blocked, started, failed }
    private let preferences: UserDefaults
    private let key = "reviewedActions.v1"
    private let launch: (String, [String]) throws -> Void
    private var grants: Set<String>

    init(preferences: UserDefaults, launch: @escaping (String, [String]) throws -> Void = { path, arguments in
        let task = Process()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = arguments
        try task.run()
    }) {
        self.preferences = preferences
        self.launch = launch
        grants = Set(preferences.stringArray(forKey: key) ?? [])
    }

    func allows(_ action: ReviewableAction, scope: UUID) -> Bool {
        grants.contains(action.fingerprint(in: scope))
    }

    func replaceGrants(_ approved: [ReviewableAction], scope: UUID) {
        let next = Set(approved.map { $0.fingerprint(in: scope) })
        guard grants != next else { return }
        grants = next
        preferences.set(Array(next), forKey: key)
    }

    func run(_ action: ReviewableAction, scope: UUID) -> Result {
        guard allows(action, scope: scope) else { return .blocked }
        guard !action.content.isEmpty, !action.content.utf8.contains(0) else { return .failed }
        do {
            switch action.kind {
            case .shortcut:
                guard !action.content.hasPrefix("-") else { return .failed }
                try launch("/usr/bin/shortcuts", ["run", action.content])
            case .script, .pinnedScript:
                try launch("/bin/zsh", ["-c", action.content])
            }
            return .started
        } catch { return .failed }
    }
}
