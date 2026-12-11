// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import Foundation

// MARK: - Bilingual Localization Engine (English + Spanish, Auto-Detect + Instant Switch)

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case system = "system"
    case english = "en"
    case spanish = "es"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system:
            return L10n.isSpanish ? "Automático (macOS)" : "Auto (macOS)"
        case .english:
            return "English"
        case .spanish:
            return "Español"
        }
    }

    var shortCode: String {
        switch self {
        case .system: return L10n.isSpanish ? "AUTO·ES" : "AUTO·EN"
        case .english: return "EN"
        case .spanish: return "ES"
        }
    }
}

enum L10n {
    private static let lock = NSLock()
    private static var _mode: AppLanguage = .system

    static var mode: AppLanguage {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _mode
        }
        set {
            lock.lock()
            _mode = newValue
            lock.unlock()
        }
    }

    static var isSpanish: Bool {
        switch mode {
        case .spanish:
            return true
        case .english:
            return false
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return preferred.hasPrefix("es")
        }
    }

    static var locale: Locale {
        Locale(identifier: isSpanish ? "es_ES" : "en_US")
    }

    static var primarySpellLanguage: String {
        isSpanish ? "es" : "en"
    }

    static var secondarySpellLanguage: String {
        isSpanish ? "en" : "es"
    }

    /// Concise bilingual string resolver: always English first, Spanish second.
    @inline(__always)
    static func t(_ en: String, _ es: String) -> String {
        isSpanish ? es : en
    }
}
