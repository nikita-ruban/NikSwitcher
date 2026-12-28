import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import OSLog

@MainActor
final class CorrectionExecutor {
    private let logger = Logger(subsystem: "com.nikitaruban.nikswitcher", category: "Replacement")
    private enum Method { case accessibility, unicode }
    private var methods: [pid_t: Method] = [:]

    private func remember(_ method: Method, for pid: pid_t) {
        if methods.count >= 16, methods[pid] == nil { methods.removeAll() }
        methods[pid] = method
    }

    enum Outcome {
        case applied(TextContext)
        case refused
        case uncertain
    }

    /// Select and verify the word before sending any text. The editor must
    /// confirm the replacement and final caret before the layout changes.
    func replace(
        original: String, replacement: String, context: TextContext,
        preferDirect: Bool = false,
        isCurrent: @escaping @MainActor () -> Bool
    ) async -> Outcome {
        guard original.utf16.count <= 65, replacement.utf16.count <= 65,
              !original.isEmpty, !replacement.isEmpty, original != replacement,
              let current = TextContext.focused(allowSelection: true), current.sameField(as: context),
              current.caret == context.caret, current.selectionLength == context.selectionLength,
              isCurrent(), !IsSecureEventInputEnabled() else {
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
            guard await selectSuffix(original, location: location, context: current, isCurrent: isCurrent) else {
                logger.notice("Replacement refused: range selection unconfirmed")
                return .refused
            }
        }

        guard let confirmed = TextContext.focused(allowSelection: true), confirmed.sameField(as: context),
              confirmed.matchesSelection(original, startingAt: location), isCurrent(),
              !IsSecureEventInputEnabled() else { return .refused }

        // A synchronous AX edit can eliminate the event-posting round trip
        // during continuous typing. Verify its actual effect immediately.
        let startedWithDirect = preferDirect && methods[context.pid] != .unicode
        if startedWithDirect {
            let direct = confirmed.replaceSelection(with: replacement)
            logger.notice("Automatic AX replacement result: \(direct.rawValue, privacy: .public)")
            if direct == .success,
               let result = await confirmReplacement(replacement, location: location, context: context,
                                                       isCurrent: isCurrent, attempts: 4, interval: .milliseconds(5)) {
                remember(.accessibility, for: context.pid)
                return .applied(result)
            }
            guard let remaining = TextContext.focused(allowSelection: true), remaining.sameField(as: context),
                  remaining.matchesSelection(original, startingAt: location), isCurrent(),
                  !IsSecureEventInputEnabled() else { return .uncertain }
        }

        var attemptedUnicode = false
        if CGPreflightPostEventAccess(), let source = CGEventSource(stateID: .privateState),
           let insertion = unicodePair(replacement, source: source) {
            // Some editors return AX success without editing the text. A text
            // input event over a verified selection follows their normal edit path.
            logger.notice("Posting Unicode replacement to verified field")
            insertion.forEach { $0.postToPid(context.pid) }
            attemptedUnicode = true
            if let result = await confirmReplacement(replacement, location: location,
                                                       context: context, isCurrent: isCurrent,
                                                       attempts: preferDirect ? 16 : 20,
                                                       interval: .milliseconds(preferDirect ? 5 : 15)) {
                remember(.unicode, for: context.pid)
                return .applied(result)
            }
        }

        if startedWithDirect {
            logger.notice("Automatic replacement did not confirm")
            return .uncertain
        }

        // If the first operation did nothing, the identical original selection
        // must still be present. Never repeat an uncertain or partial edit.
        guard let remaining = TextContext.focused(allowSelection: true), remaining.sameField(as: context),
              remaining.matchesSelection(original, startingAt: location), isCurrent(),
              !IsSecureEventInputEnabled() else {
            logger.notice("Replacement unconfirmed; original selection no longer available")
            return attemptedUnicode ? .uncertain : .refused
        }

        let direct = remaining.replaceSelection(with: replacement)
        logger.notice("AX replacement result: \(direct.rawValue, privacy: .public)")
        if let result = await confirmReplacement(replacement, location: location,
                                                   context: context, isCurrent: isCurrent) {
            remember(.accessibility, for: context.pid)
            return .applied(result)
        }
        logger.notice("Replacement unconfirmed after both available methods")
        return .uncertain
    }

    private func selectSuffix(
        _ original: String, location: Int, context: TextContext,
        isCurrent: @escaping @MainActor () -> Bool
    ) async -> Bool {
        if context.select(location: location, length: original.utf16.count),
           await waitForSelection(original, location: location, context: context, isCurrent: isCurrent) {
            return true
        }

        // Only use Shift-Left if AX left the original caret and text untouched.
        guard let current = TextContext.focused(), current.sameField(as: context),
              current.caret == context.caret, current.containsSuffix(original, requiringWordBoundary: true),
              isCurrent(), !IsSecureEventInputEnabled(), CGPreflightPostEventAccess(),
              let source = CGEventSource(stateID: .privateState),
              let pair = keyPair(UInt16(kVK_LeftArrow), modifiers: .maskShift, source: source) else { return false }
        for _ in original {
            guard isCurrent(), !IsSecureEventInputEnabled() else { return false }
            pair.forEach { $0.postToPid(context.pid) }
        }
        return await waitForSelection(original, location: location, context: context, isCurrent: isCurrent)
    }

    private func waitForSelection(
        _ original: String, location: Int, context: TextContext,
        isCurrent: @escaping @MainActor () -> Bool
    ) async -> Bool {
        for _ in 0..<12 {
            guard isCurrent(), !IsSecureEventInputEnabled() else { return false }
            if let candidate = TextContext.focused(allowSelection: true), candidate.sameField(as: context),
               candidate.matchesSelection(original, startingAt: location) { return true }
            try? await Task.sleep(for: .milliseconds(15))
        }
        return false
    }

    private func confirmReplacement(
        _ replacement: String, location: Int, context: TextContext,
        isCurrent: @escaping @MainActor () -> Bool,
        attempts: Int = 20, interval: Duration = .milliseconds(15)
    ) async -> TextContext? {
        let expectedCaret = location + replacement.utf16.count
        for _ in 0..<attempts {
            guard isCurrent(), !IsSecureEventInputEnabled() else { return nil }
            if let result = TextContext.focused(allowSelection: true), result.sameField(as: context) {
                if result.caret == expectedCaret, result.containsSuffix(replacement) {
                    logger.notice("Replacement text and caret confirmed")
                    return result
                }
                // A direct AX edit can keep the new text selected. Collapse only
                // the exact confirmed replacement, never an unrelated selection.
                if result.matchesSelection(replacement, startingAt: location) {
                    _ = result.select(location: expectedCaret, length: 0)
                }
            }
            try? await Task.sleep(for: interval)
        }
        return nil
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
        characters.withUnsafeBufferPointer { buffer in
            pair[0].keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
        }
        return pair
    }
}
