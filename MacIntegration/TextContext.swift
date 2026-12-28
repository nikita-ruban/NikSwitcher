import AppKit
import ApplicationServices
import Carbon.HIToolbox
import InputCore
import OSLog

@MainActor
struct TextFieldIdentity {
    let element: AXUIElement
    let pid: pid_t
    let bundleIdentifier: String

    func sameField(as other: TextFieldIdentity) -> Bool {
        pid == other.pid && CFEqual(element, other.element)
    }
}

/// Verifies an exact, small suffix at a collapsed caret before and after a correction.
/// No full-document values are retrieved when the editor lacks a bounded-range API,
/// except for a short field whose reported character count is within the fixed limit.
@MainActor
struct TextContext {
    let element: AXUIElement
    let pid: pid_t
    let caret: Int
    let selectionLength: Int

    private static let logger = Logger(subsystem: "com.nikitaruban.nikswitcher", category: "TextContext")

    static func focusedField(diagnose: Bool = false) -> TextFieldIdentity? {
        guard AXIsProcessTrusted(), !IsSecureEventInputEnabled(),
              let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            if diagnose { logger.notice("Focused field unavailable: access, secure input or foreground") }
            return nil
        }
        let application = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(application, 0.12)
        guard let raw = attribute(application, kAXFocusedUIElementAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID() else {
            if diagnose { logger.notice("Focused AX element unavailable") }
            return nil
        }
        let element = raw as! AXUIElement
        // Reject secure fields, read-only/non-text controls and ambiguous selections.
        guard let role = attribute(element, kAXRoleAttribute) as? String,
              [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role),
              attribute(element, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole else {
            if diagnose { logger.notice("Focused element is not a supported non-secure text field") }
            return nil
        }
        return TextFieldIdentity(element: element, pid: app.processIdentifier,
                                 bundleIdentifier: app.bundleIdentifier ?? "")
    }

    static func focused(allowSelection: Bool = false, diagnose: Bool = false) -> TextContext? {
        guard let field = focusedField(diagnose: diagnose) else { return nil }
        return context(for: field, allowSelection: allowSelection, diagnose: diagnose)
    }

    static func context(for field: TextFieldIdentity, allowSelection: Bool = false, diagnose: Bool = false) -> TextContext? {
        guard let range = selection(of: field.element, diagnose: diagnose), range.length >= 0,
              range.location >= 0, range.location <= Int.max - range.length else {
            if diagnose { logger.notice("Focused field range unavailable or invalid") }
            return nil
        }
        guard allowSelection || range.length == 0 else {
            if diagnose { logger.notice("Focused field has a non-empty selection") }
            return nil
        }
        return TextContext(element: field.element, pid: field.pid, caret: range.location, selectionLength: range.length)
    }

    func sameField(as other: TextContext) -> Bool { pid == other.pid && CFEqual(element, other.element) }
    func sameField(as field: TextFieldIdentity) -> Bool { pid == field.pid && CFEqual(element, field.element) }

    /// Permit editable document and chat fields. Browser address bars and
    /// code/terminal applications require a separate compatibility policy.
    static func supportsAutomaticCorrection(in field: TextFieldIdentity) -> Bool {
        guard let role = attribute(field.element, kAXRoleAttribute) as? String,
              [kAXTextFieldRole, kAXTextAreaRole].contains(role) else { return false }
        let excluded = ["com.apple.Terminal", "com.googlecode.iterm2", "com.apple.dt.Xcode",
                        "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92"]
        guard !excluded.contains(field.bundleIdentifier) else { return false }

        let editable = [kAXValueAttribute, kAXSelectedTextAttribute].contains { name in
            var settable: DarwinBoolean = false
            return AXUIElementIsAttributeSettable(field.element, name as CFString, &settable) == .success && settable.boolValue
        }
        let knownChat = ["com.openai.codex", "com.openai.chatgpt", "com.tdesktop.Telegram"].contains(field.bundleIdentifier)
        guard editable || knownChat else { return false }

        let browser = ["com.google.Chrome", "com.apple.Safari", "org.mozilla.firefox",
                       "com.microsoft.edgemac", "com.brave.Browser"].contains(field.bundleIdentifier)
        if browser {
            // Require a web-area ancestor to exclude the omnibox and browser controls.
            var ancestor = field.element
            for _ in 0..<12 {
                guard let raw = attribute(ancestor, kAXParentAttribute),
                      CFGetTypeID(raw) == AXUIElementGetTypeID() else { return false }
                ancestor = raw as! AXUIElement
                if attribute(ancestor, kAXRoleAttribute) as? String == "AXWebArea" { return true }
            }
            return false
        }
        return role == kAXTextAreaRole || knownChat
    }

    func containsSuffix(_ text: String, requiringWordBoundary: Bool = false) -> Bool {
        let length = text.utf16.count
        guard selectionLength == 0, length > 0, caret >= length,
              string(in: CFRange(location: caret - length, length: length)) == text else { return false }
        if requiringWordBoundary, caret > length {
            guard let previous = string(in: CFRange(location: caret - length - 1, length: 1)),
                  previous.unicodeScalars.allSatisfy({ !CharacterSet.alphanumerics.contains($0) && !"_-@./'".unicodeScalars.contains($0) }) else { return false }
        }
        return true
    }

    /// An explicit selection is eligible for manual correction if it is one word.
    func selectedWord(allowLayoutPunctuation: Bool = false) -> (word: String, separator: String)? {
        guard selectionLength > 0, selectionLength <= 65,
              let selected = string(in: CFRange(location: caret, length: selectionLength)) else { return nil }
        let separator = selected.hasSuffix(" ") ? " " : ""
        let word = separator.isEmpty ? selected : String(selected.dropLast())
        guard !word.isEmpty, word.utf16.count <= 64,
              word.allSatisfy({ Self.isWordCharacter($0, allowLayoutPunctuation: allowLayoutPunctuation) }) else { return nil }
        return (word, separator)
    }

    private static func isWordCharacter(_ character: Character, allowLayoutPunctuation: Bool) -> Bool {
        character.utf16.count == 1
            && (character.unicodeScalars.allSatisfy { CharacterSet.letters.contains($0) }
                || (allowLayoutPunctuation && LanguageDetector.isLayoutPunctuation(String(character))))
    }

    /// Read at most one word and its boundary, on a correction candidate only.
    /// A trailing space is kept when the user has just completed the word.
    func wordBeforeCaret(allowLayoutPunctuation: Bool = false) -> (word: String, separator: String)? {
        guard selectionLength == 0, caret > 0 else { return nil }
        let length = min(caret, 66)
        guard let tail = string(in: CFRange(location: caret - length, length: length)) else { return nil }
        let separator = tail.hasSuffix(" ") ? " " : ""
        let before = separator.isEmpty ? tail[...] : tail.dropLast()
        let word = String(before.reversed().prefix {
            Self.isWordCharacter($0, allowLayoutPunctuation: allowLayoutPunctuation)
        }.reversed())
        guard !word.isEmpty, word.utf16.count <= 64,
              containsSuffix(word + separator, requiringWordBoundary: true) else { return nil }
        // Do not infer a complete word when the next character is another letter.
        if separator.isEmpty, let next = string(in: CFRange(location: caret, length: 1)),
           next.unicodeScalars.contains(where: { CharacterSet.alphanumerics.contains($0) || "_-@./'".unicodeScalars.contains($0) }) {
            return nil
        }
        return (word, separator)
    }

    func select(location: Int, length: Int) -> Bool {
        var range = CFRange(location: location, length: length)
        guard let value = AXValueCreate(.cfRange, &range) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, value) == .success
    }

    /// Replace the verified selection directly when the editor supports AXSelectedText.
    func replaceSelection(with text: String) -> AXError {
        var settable: DarwinBoolean = false
        let attribute = kAXSelectedTextAttribute as CFString
        let status = AXUIElementIsAttributeSettable(element, attribute, &settable)
        guard status == .success else { return status }
        guard settable.boolValue else { return .attributeUnsupported }
        return AXUIElementSetAttributeValue(element, attribute, text as CFString)
    }

    func matchesText(_ text: String, startingAt location: Int) -> Bool {
        guard location >= 0, location <= Int.max - text.utf16.count else { return false }
        return string(in: CFRange(location: location, length: text.utf16.count)) == text
    }

    func matchesSelection(_ text: String, startingAt location: Int) -> Bool {
        caret == location && selectionLength == text.utf16.count &&
            matchesText(text, startingAt: location)
    }

    private func string(in range: CFRange) -> String? {
        var range = range
        guard let parameter = AXValueCreate(.cfRange, &range) else { return nil }
        var result: CFTypeRef?
        if AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString, parameter, &result) == .success,
           let text = result as? String { return text }

        // An explicitly selected range may be readable even in editors without
        // AXStringForRange. Match its length before using the selected text.
        if range.location == caret, range.length == selectionLength, selectionLength > 0,
           let text = Self.attribute(element, kAXSelectedTextAttribute) as? String,
           text.utf16.count == selectionLength { return text }

        // Small, bounded plain fields sometimes expose only AXValue.
        guard let count = Self.attribute(element, kAXNumberOfCharactersAttribute) as? Int,
              count <= 4096, count >= 0,
              let value = Self.attribute(element, kAXValueAttribute) as? String, value.utf16.count <= 4096,
              range.location >= 0, range.length >= 0, range.location + range.length <= value.utf16.count else { return nil }
        return (value as NSString).substring(with: NSRange(location: range.location, length: range.length))
    }

    private static func selection(of element: AXUIElement, diagnose: Bool) -> CFRange? {
        var raw: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &raw)
        if status == .success, let raw, let range = decodeRange(raw) { return range }

        // Text editors may expose the plural selection attribute instead.
        var multiple: CFTypeRef?
        let multipleStatus = AXUIElementCopyAttributeValue(element, kAXSelectedTextRangesAttribute as CFString, &multiple)
        if multipleStatus == .success, let values = multiple as? [CFTypeRef],
           values.count == 1, let range = decodeRange(values[0]) { return range }
        if diagnose {
            logger.notice("AX range attributes: single=\(status.rawValue, privacy: .public), multiple=\(multipleStatus.rawValue, privacy: .public)")
        }
        return nil
    }

    private static func decodeRange(_ raw: CFTypeRef) -> CFRange? {
        guard CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        let value = raw as! AXValue
        var range = CFRange()
        guard AXValueGetType(value) == .cfRange, AXValueGetValue(value, .cfRange, &range),
              range.location >= 0, range.location < Int.max, range.length >= 0,
              range.location <= Int.max - range.length else { return nil }
        return range
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }
}
