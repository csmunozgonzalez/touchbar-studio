// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// All file access is serialized by TouchBarStore on the main actor.
final class ConfigurationStore {
    enum Failure: LocalizedError {
        case invalid, incompatible, changed, protectedFile
        var errorDescription: String? {
            switch self {
            case .invalid: return L10n.t("Invalid configuration.", "Configuración inválida.")
            case .incompatible: return L10n.t("Unsupported version.", "Versión incompatible.")
            case .changed: return L10n.t("File changed on disk. Reload first.", "El archivo cambió en disco. Vuelve a cargarlo.")
            case .protectedFile: return L10n.t("Choose a different file.", "Elige otro archivo.")
            }
        }
    }

    let url: URL
    var backup: URL { url.appendingPathExtension("bak") }
    var original: URL { url.appendingPathExtension("pre-1.1.2") }
    private var lastRead: Data?
    private(set) var blocked = true
    private(set) var needsMigration = false

    init(directory: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/TouchBarStudio")) {
        url = directory.appendingPathComponent("config.json")
    }

    private func readIfPresent(_ path: URL) throws -> Data? {
        do { return try Data(contentsOf: path) }
        catch CocoaError.fileReadNoSuchFile { return nil }
    }

    func load() throws -> StudioConfigV3? {
        blocked = true
        lastRead = try readIfPresent(url)
        guard let data = lastRead else {
            guard try readIfPresent(backup) == nil, try readIfPresent(original) == nil else { throw Failure.invalid }
            blocked = false
            return nil
        }
        let config = try Self.decode(data)
        needsMigration = config.schemaVersion == nil || config.authorizationScope == nil
        blocked = false
        return config
    }

    static func decode(_ data: Data) throws -> StudioConfigV3 {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Failure.invalid }
        let version = object["schemaVersion"] ?? object["version"]
        if let version, ![2, 3].contains(version as? Int ?? -1) { throw Failure.incompatible }
        let decoder = JSONDecoder()
        var config: StudioConfigV3
        if object["profiles"] == nil {
            guard version as? Int != 3 else { throw Failure.invalid }
            let old = try decoder.decode(LegacyStudioConfigV2.self, from: data)
            guard !old.buttons.isEmpty else { throw Failure.invalid }
            config = StudioConfigV3(profiles: [TouchBarProfile(name: L10n.t("Main", "Principal"), buttons: old.buttons)])
            config.schemaVersion = nil
            config.barTheme = old.barTheme ?? .light
            config.keepControlStripOnRight = old.keepControlStripOnRight ?? false
            config.showLiveClock = old.showLiveClock ?? true
            config.showLiveBattery = old.showLiveBattery ?? true
            config.liveBarEnabled = old.liveBarEnabled ?? true
            config.appAppearance = old.appAppearance ?? .light
        } else {
            guard version as? Int != 2 else { throw Failure.invalid }
            // Fill only known missing settings. Never fabricate profiles or replace malformed values.
            func defaults<T: Encodable>(_ value: T) throws -> [String: Any] {
                try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any] ?? [:]
            }
            var base = try defaults(StudioConfigV3(profiles: []))
            base.removeValue(forKey: "schemaVersion")
            object.merge(base) { existing, _ in existing }
            if var mini = object["miniApps"] as? [String: Any] {
                mini.merge(try defaults(MiniAppsConfig())) { existing, _ in existing }
                object["miniApps"] = mini
            }
            if var idle = object["idleConfig"] as? [String: Any] {
                idle.merge(try defaults(IdleAnimationConfig())) { existing, _ in existing }
                object["idleConfig"] = idle
            }
            config = try decoder.decode(StudioConfigV3.self, from: JSONSerialization.data(withJSONObject: object))
        }
        try validate(config)
        return config
    }

    private static func validate(_ config: StudioConfigV3) throws {
        let profiles = config.profiles
        let widgets = config.rightWidgets ?? []
        let apps = config.miniApps ?? MiniAppsConfig()
        let idle = config.idleConfig ?? IdleAnimationConfig()
        var ids = Set<UUID>()
        func valid(_ id: UUID, _ width: Double) -> Bool {
            (1...512).contains(width) && ids.insert(id).inserted
        }
        guard config.schemaVersion == nil || config.schemaVersion == 3,
              profiles.indices.contains(config.activeProfileIndex),
              profiles.allSatisfy({ valid($0.id, $0.effectiveWidth) && $0.buttons.allSatisfy { valid($0.id, $0.width) } }),
              widgets.allSatisfy({ valid($0.id, $0.width) }),
              apps.todos.allSatisfy({ ids.insert($0.id).inserted }),
              (1...1440).contains(apps.pomoWorkMinutes), (1...1440).contains(apps.pomoBreakMinutes),
              (0...10080).contains(apps.caffeineDurationMinutes), (0...1_000_000).contains(apps.pomoCompletedToday),
              (0.15...1).contains(config.touchBarBrightness ?? 1),
              (1...86400).contains(idle.timeoutSeconds), (0.1...10).contains(idle.speed)
        else { throw Failure.invalid }
    }

    func save(_ config: StudioConfigV3, recovering: Bool = false) throws {
        guard !blocked || recovering else { throw Failure.invalid }
        try Self.validate(config)
        let data = try JSONEncoder().encode(config)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let current = try readIfPresent(url)
        if !recovering && current != lastRead {
            blocked = true
            throw Failure.changed
        }
        if let current {
            if recovering {
                // Preserve even invalid bytes. Leave the last usable backup untouched.
                try current.write(to: url.appendingPathExtension("preserved-" + UUID().uuidString), options: .atomic)
            } else {
                if needsMigration, try readIfPresent(original) == nil {
                    try current.write(to: original, options: .atomic)
                }
                try current.write(to: backup, options: .atomic)
            }
        }
        try data.write(to: url, options: .atomic)
        lastRead = data
        blocked = false
        needsMigration = false
    }

    func export(_ config: StudioConfigV3, to destination: URL) throws {
        let path = destination.resolvingSymlinksInPath().standardizedFileURL
        guard ![url, backup, original].contains(where: { $0.resolvingSymlinksInPath().standardizedFileURL == path })
        else { throw Failure.protectedFile }
        try Self.validate(config)
        var copy = config
        copy.authorizationScope = nil
        try JSONEncoder().encode(copy).write(to: destination, options: .atomic)
    }
}
