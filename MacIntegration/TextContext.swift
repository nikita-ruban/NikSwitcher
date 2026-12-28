import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// Verifies an exact, small suffix at a collapsed caret before and after a correction.
/// No full-document values are retrieved when the editor lacks a bounded-range API,
/// except for a short field whose reported character count is within the fixed limit.
@MainActor
struct TextContext {
    let element: AXUIElement
    let pid: pid_t
    let caret: Int
    let selectionLength: Int

    static func focused(allowSelection: Bool = false) -> TextContext? {
        guard AXIsProcessTrusted(), !IsSecureEventInputEnabled(),
              let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        let application = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(application, 0.12)
        guard let raw = attribute(application, kAXFocusedUIElementAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        let element = raw as! AXUIElement
        // Reject secure fields, read-only/non-text controls and ambiguous selections.
        guard let role = attribute(element, kAXRoleAttribute) as? String,
              [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role),
              attribute(element, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole,
              let range = selection(of: element), range.length >= 0, (allowSelection || range.length == 0), range.location >= 0 else { return nil }
        return TextContext(element: element, pid: app.processIdentifier, caret: range.location, selectionLength: range.length)
    }

    func sameField(as other: TextContext) -> Bool { pid == other.pid && CFEqual(element, other.element) }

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

    func matchesSelection(_ text: String, startingAt location: Int) -> Bool {
        caret == location && selectionLength == text.utf16.count &&
            string(in: CFRange(location: caret, length: selectionLength)) == text
    }

    private func string(in range: CFRange) -> String? {
        var range = range
        guard let parameter = AXValueCreate(.cfRange, &range) else { return nil }
        var result: CFTypeRef?
        if AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString, parameter, &result) == .success,
           let text = result as? String { return text }

        // Small, bounded plain fields sometimes expose only AXValue.
        guard let count = Self.attribute(element, kAXNumberOfCharactersAttribute) as? Int,
              count <= 4096, count >= 0,
              let value = Self.attribute(element, kAXValueAttribute) as? String, value.utf16.count <= 4096,
              range.location >= 0, range.length >= 0, range.location + range.length <= value.utf16.count else { return nil }
        return (value as NSString).substring(with: NSRange(location: range.location, length: range.length))
    }

    private static func selection(of element: AXUIElement) -> CFRange? {
        guard let raw = attribute(element, kAXSelectedTextRangeAttribute), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        let value = raw as! AXValue
        var range = CFRange()
        guard AXValueGetType(value) == .cfRange, AXValueGetValue(value, .cfRange, &range) else { return nil }
        return range
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }
}
