import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import OSLog

@MainActor
struct CorrectionExecutor {
    private let logger = Logger(subsystem: "com.nikitaruban.nikswitcher", category: "Replacement")

    enum Outcome {
        case applied(TextContext)
        case refused
        case uncertain
    }

    /// Select a verified suffix, then insert it in one operation. Unlike deleting
    /// characters before insertion, a failed selection leaves the user's text intact.
    func replace(
        original: String, replacement: String, context: TextContext,
        isCurrent: @escaping @MainActor () -> Bool
    ) async -> Outcome {
        guard original.utf16.count <= 65, replacement.utf16.count <= 65,
              !original.isEmpty, !replacement.isEmpty,
              let current = TextContext.focused(allowSelection: true), current.sameField(as: context),
              current.caret == context.caret, current.selectionLength == context.selectionLength, isCurrent(),
              !IsSecureEventInputEnabled() else {
            logger.notice("Replacement refused: context or suffix changed")
            return .refused
        }
        let location: Int
        if current.selectionLength > 0 {
            location = current.caret
            guard current.matchesSelection(original, startingAt: location) else { return .refused }
        } else {
            guard current.containsSuffix(original, requiringWordBoundary: true) else {
                logger.notice("Replacement refused: suffix does not match")
                return .refused
            }
            location = current.caret - original.utf16.count
        }
        if current.selectionLength == 0, !current.select(location: location, length: original.utf16.count) {
            // Some editors provide a readable AX range but not a writable one.
            // A Shift-Left selection is non-destructive, and must verify before insertion.
            guard let selection = TextContext.focused(), selection.sameField(as: context),
                  selection.caret == context.caret, isCurrent(),
                  CGPreflightPostEventAccess(), let source = CGEventSource(stateID: .privateState),
                  let pair = keyPair(UInt16(kVK_LeftArrow), modifiers: .maskShift, source: source) else { return .refused }
            for _ in original {
                guard isCurrent(), !IsSecureEventInputEnabled() else { return .refused }
                pair.forEach { $0.postToPid(context.pid) }
            }
        }
        var selected: TextContext?
        for _ in 0..<12 {
            guard isCurrent(), !IsSecureEventInputEnabled() else { return .refused }
            if let candidate = TextContext.focused(allowSelection: true), candidate.sameField(as: context),
               candidate.matchesSelection(original, startingAt: location) { selected = candidate; break }
            try? await Task.sleep(for: .milliseconds(12))
        }
        guard let selected, isCurrent(), !IsSecureEventInputEnabled() else { return .refused }
        // Reconfirm the selected range immediately before the single Unicode insertion.
        guard let confirmed = TextContext.focused(allowSelection: true), confirmed.sameField(as: selected),
              confirmed.matchesSelection(original, startingAt: location), isCurrent() else { return .refused }
        let direct = confirmed.replaceSelection(with: replacement)
        logger.notice("AX replacement result: \(direct.rawValue, privacy: .public)")
        if direct != .success {
            // Fall back only if the editor explicitly rejected the write and the same
            // selection still exists. Other errors may have occurred after mutation.
            guard [.attributeUnsupported, .notImplemented].contains(direct),
                  isCurrent(), !IsSecureEventInputEnabled(),
                  let fallback = TextContext.focused(allowSelection: true),
                  fallback.sameField(as: confirmed), fallback.matchesSelection(original, startingAt: location),
                  CGPreflightPostEventAccess(), let source = CGEventSource(stateID: .privateState),
                  let insertion = unicodePair(replacement, source: source) else { return .uncertain }
            insertion.forEach { $0.postToPid(context.pid) }
        }
        let expectedCaret = location + replacement.utf16.count
        for _ in 0..<12 {
            guard isCurrent(), !IsSecureEventInputEnabled() else { return .uncertain }
            if let result = TextContext.focused(allowSelection: true), result.sameField(as: context) {
                if result.caret == expectedCaret, result.containsSuffix(replacement) { return .applied(result) }
                if direct == .success, result.matchesSelection(replacement, startingAt: location) {
                    // AX writes may leave the replacement selected.
                    _ = result.select(location: expectedCaret, length: 0)
                }
            }
            try? await Task.sleep(for: .milliseconds(12))
        }
        return .uncertain
    }

    private func keyPair(_ code: UInt16, modifiers: CGEventFlags = [], source: CGEventSource) -> [CGEvent]? {
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: false) else { return nil }
        for event in [down, up] {
            event.flags = modifiers
            event.setIntegerValueField(.eventSourceUserData, value: KeyboardEventTap.syntheticMarker)
        }
        return [down, up]
    }

    private func unicodePair(_ text: String, source: CGEventSource) -> [CGEvent]? {
        guard let pair = keyPair(0, source: source) else { return nil }
        let characters = Array(text.utf16)
        for event in pair {
            characters.withUnsafeBufferPointer { buffer in
                event.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
            }
        }
        return pair
    }
}
