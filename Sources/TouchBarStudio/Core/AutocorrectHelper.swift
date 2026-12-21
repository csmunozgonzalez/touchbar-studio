// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import AppKit
import ApplicationServices

// MARK: - 1-Tap Universal Autocorrect Helper (Spanish + English Preservation)

@MainActor
enum AutocorrectHelper {
    private(set) static var lastInternalChange: Int?
    private(set) static var isBusy = false {
        didSet {
            if !isBusy { lastInternalChange = NSPasteboard.general.changeCount }
        }
    }

    static func runOnFocusedField(onStatus: @escaping (String) -> Void) {
        guard !isBusy else { return }
        isBusy = true

        let pb = NSPasteboard.general
        let savedString = pb.string(forType: .string)
        let savedRTF = pb.data(forType: .rtf)
        let savedHTML = pb.data(forType: .html)
        let initialCount = pb.changeCount

        let restoreClipboard = {
            pb.clearContents()
            var wroteAny = false
            if let s = savedString { pb.setString(s, forType: .string); wroteAny = true }
            if let rtf = savedRTF { pb.setData(rtf, forType: .rtf); wroteAny = true }
            if let html = savedHTML { pb.setData(html, forType: .html); wroteAny = true }
            if !wroteAny { pb.clearContents() }
        }

        // Step 1: Try copying current selection with ⌘C
        postCmdKey(8) // kVK_ANSI_C

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
            if pb.changeCount != initialCount {
                processCopiedText(pb: pb, restoreClipboard: restoreClipboard, onStatus: onStatus)
            } else {
                // Nothing selected -> select all in focused field (⌘A) then copy (⌘C)
                postCmdKey(0) // kVK_ANSI_A
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                    let beforeSecondCopy = pb.changeCount
                    postCmdKey(8) // kVK_ANSI_C
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
                        if pb.changeCount == beforeSecondCopy {
                            isBusy = false
                            onStatus(L10n.t("No text detected in active field", "No se detectó texto en el campo activo"))
                            return
                        }
                        processCopiedText(pb: pb, restoreClipboard: restoreClipboard, onStatus: onStatus)
                    }
                }
            }
        }
    }

    private static func processCopiedText(
        pb: NSPasteboard,
        restoreClipboard: @escaping () -> Void,
        onStatus: @escaping (String) -> Void
    ) {
        guard let original = pb.string(forType: .string), !original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            restoreClipboard()
            isBusy = false
            onStatus(L10n.t("No text detected to check", "No se detectó texto para corregir"))
            return
        }

        guard original.count <= 15000 else {
            restoreClipboard()
            isBusy = false
            onStatus(L10n.t("Text is too long for instant spell-check", "Texto demasiado largo para corrección instantánea"))
            return
        }

        let (corrected, fixCount) = autocorrectText(original)
        if fixCount == 0 || corrected == original {
            restoreClipboard()
            isBusy = false
            onStatus(L10n.t("No spelling errors found", "Texto sin errores detectados"))
            return
        }

        pb.clearContents()
        pb.setString(corrected, forType: .string)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            postCmdKey(9) // kVK_ANSI_V
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                restoreClipboard()
                isBusy = false
                onStatus(L10n.t(
                    "Fixed \(fixCount) word\(fixCount == 1 ? "" : "s")",
                    "Corregidas \(fixCount) palabra\(fixCount == 1 ? "" : "s")"
                ))
            }
        }
    }

    private static func postCmdKey(_ virtualKey: CGKeyCode) {
        guard let src = CGEventSource(stateID: .combinedSessionState),
              let down = CGEvent(keyboardEventSource: src, virtualKey: virtualKey, keyDown: true),
              let up = CGEvent(keyboardEventSource: src, virtualKey: virtualKey, keyDown: false) else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    static func autocorrectText(_ text: String) -> (String, Int) {
        let primaryLang = L10n.primarySpellLanguage
        let secondaryLang = L10n.secondarySpellLanguage
        let checker = NSSpellChecker.shared
        let ns = text as NSString
        let mutable = NSMutableString(string: text)
        var offset = 0
        var replacements: [(NSRange, String)] = []
        let skipChars = CharacterSet.decimalDigits.union(CharacterSet(charactersIn: "/\\_@#:=.~$"))
        let boundarySkip: Set<Character> = ["/", "\\", "_", "@", "#", ":", "~"]

        while offset < ns.length {
            let range = checker.checkSpelling(
                of: text,
                startingAt: offset,
                language: primaryLang,
                wrap: false,
                inSpellDocumentWithTag: 0,
                wordCount: nil
            )
            if range.location == NSNotFound || range.location < offset { break }
            offset = range.location + range.length
            let word = ns.substring(with: range)

            // Skip single characters, numbers, symbols, ALL-CAPS acronyms, and camelCase/PascalCase tech terms
            if word.count <= 1 { continue }
            if word.rangeOfCharacter(from: skipChars) != nil { continue }
            if word == word.uppercased() && word != word.lowercased() { continue }
            if word.dropFirst().contains(where: { $0.isUppercase }) { continue }

            // Skip tokens embedded in URLs, file paths, handles, emails, or dotted identifiers (e.g. foo.bar)
            if range.location > 0 {
                let prevStr = ns.substring(with: NSRange(location: range.location - 1, length: 1))
                if let ch = prevStr.first, boundarySkip.contains(ch) { continue }
                if chIsDotConnected(ns, dotIndex: range.location - 1, before: true) { continue }
            }
            if range.location + range.length < ns.length {
                let nextStr = ns.substring(with: NSRange(location: range.location + range.length, length: 1))
                if let ch = nextStr.first, boundarySkip.contains(ch) { continue }
                if chIsDotConnected(ns, dotIndex: range.location + range.length, before: false) { continue }
            }

            // Preserve valid words in the secondary language (EN/ES bilingual safety)
            let secondaryCheck = checker.checkSpelling(
                of: word,
                startingAt: 0,
                language: secondaryLang,
                wrap: false,
                inSpellDocumentWithTag: 0,
                wordCount: nil
            )
            if secondaryCheck.location == NSNotFound { continue }

            // Preserve capitalized proper nouns mid-sentence
            let isCapitalized = word.first?.isUppercase == true
            let isSentenceStart: Bool = {
                if range.location == 0 { return true }
                let prefix = ns.substring(to: range.location).trimmingCharacters(in: .whitespaces)
                guard let last = prefix.last else { return true }
                return ".!?\n¡¿".contains(last)
            }()
            if isCapitalized && !isSentenceStart { continue }

            if let corr = checker.correction(forWordRange: range, in: text, language: primaryLang, inSpellDocumentWithTag: 0),
               corr != word {
                replacements.append((range, corr))
            } else if let guess = checker.guesses(forWordRange: range, in: text, language: primaryLang, inSpellDocumentWithTag: 0)?.first,
                      guess != word {
                replacements.append((range, guess))
            }
        }

        for (r, rep) in replacements.reversed() {
            mutable.replaceCharacters(in: r, with: rep)
        }
        return (mutable as String, replacements.count)
    }

    private static func chIsDotConnected(_ ns: NSString, dotIndex: Int, before: Bool) -> Bool {
        guard dotIndex >= 0 && dotIndex < ns.length else { return false }
        let ch = ns.substring(with: NSRange(location: dotIndex, length: 1))
        guard ch == "." else { return false }
        let neighbor = before ? dotIndex - 1 : dotIndex + 1
        guard neighbor >= 0 && neighbor < ns.length else { return false }
        let nStr = ns.substring(with: NSRange(location: neighbor, length: 1))
        return nStr.rangeOfCharacter(from: .alphanumerics) != nil
    }
}

