import Carbon.HIToolbox
import CoreGraphics
import Foundation
import InputCore

/// Session tap on a separate run loop. Ordinary input passes through. When a
/// non-gesture shortcut is chosen, only its matching down/up events are consumed.
/// The callback captures physical key information, never Unicode text.
final class KeyboardEventTap: @unchecked Sendable {
    enum Kind: Sendable { case keyDown, flagsChanged, mouseDown, reset, shortcut, switchLayout }
    struct Event: Sendable {
        let kind: Kind
        let code: UInt16
        let flags: UInt64
        let timestamp: TimeInterval
        let revision: UInt64
        let targetPID: Int32
    }

    static let syntheticMarker: Int64 = 0x4E_49_4B_53_57
    static let commandModifiers: CGEventFlags = [.maskCommand, .maskControl, .maskShift, .maskAlternate]

    private let lock = NSLock()
    private var revision: UInt64 = 0
    private var tabEligibleRevision: UInt64?
    private var runLoop: CFRunLoop?
    private var port: CFMachPort?
    private var stopped = false
    private var sourceSupported: Bool
    private let shortcut: CorrectionShortcut
    // Accessed only by the callback on the tap's run loop.
    private var shortcutKeyDown = false
    private var layoutChord: ModifierChordRecognizer
    private let layoutShortcut: LayoutSwitchShortcut
    private let onEvent: @Sendable (Event) -> Void
    private let onStatus: @Sendable (Bool) -> Void

    init(shortcut: CorrectionShortcut, layoutShortcut: LayoutSwitchShortcut, sourceSupported: Bool, onEvent: @escaping @Sendable (Event) -> Void,
         onStatus: @escaping @Sendable (Bool) -> Void) {
        self.shortcut = shortcut
        self.layoutShortcut = layoutShortcut
        self.layoutChord = ModifierChordRecognizer(shortcut: layoutShortcut)
        self.sourceSupported = sourceSupported
        self.onEvent = onEvent
        self.onStatus = onStatus
    }

    var latestRevision: UInt64 { lock.withLock { revision } }

    /// The main-thread observer arms Tab only for the latest observed input.
    /// A navigation or focus event invalidates the eligibility immediately.
    func setTabEligible(_ eligible: Bool, revision: UInt64) {
        guard shortcut == .tab else { return }
        lock.withLock {
            guard self.revision == revision else { return }
            tabEligibleRevision = eligible ? revision : nil
        }
    }

    func setSourceSupported(_ supported: Bool) {
        lock.withLock {
            guard sourceSupported != supported else { return }
            sourceSupported = supported
            tabEligibleRevision = nil
        }
    }

    func start() { Thread.detachNewThread { [self] in run() } }

    func stop() {
        let resources = lock.withLock { () -> (CFMachPort?, CFRunLoop?) in
            stopped = true
            revision &+= 1
            return (port, runLoop)
        }
        if let port = resources.0 { CFMachPortInvalidate(port) }
        if let loop = resources.1 { CFRunLoopStop(loop) }
    }

    private func run() {
        let observed: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = observed.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap,
            options: shortcut.usesDoubleShift ? .listenOnly : .defaultTap,
            eventsOfInterest: mask, callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let consumed = Unmanaged<KeyboardEventTap>.fromOpaque(context).takeUnretainedValue().receive(type, event)
                return consumed ? nil : Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ), let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            onStatus(false)
            return
        }
        let loop = CFRunLoopGetCurrent()!
        let shouldRun = lock.withLock {
            guard !stopped else { return false }
            port = tap
            runLoop = loop
            return true
        }
        guard shouldRun else { CFMachPortInvalidate(tap); return }
        CFRunLoopAddSource(loop, source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        onStatus(true)
        if !lock.withLock({ stopped }) { CFRunLoopRun() }
        CFRunLoopRemoveSource(loop, source, .commonModes)
        CFMachPortInvalidate(tap)
        lock.withLock { port = nil; runLoop = nil }
        onStatus(false)
    }

    private var shortcutKeyCode: UInt16? {
        switch shortcut {
        case .doubleShift: nil
        case .tab: UInt16(kVK_Tab)
        case .f12, .controlShiftF12: UInt16(kVK_F12)
        case .f18: UInt16(kVK_F18)
        case .controlShiftSpace: UInt16(kVK_Space)
        }
    }

    private var shortcutModifiers: CGEventFlags {
        switch shortcut {
        case .controlShiftSpace, .controlShiftF12: [.maskControl, .maskShift]
        default: []
        }
    }

    private func receive(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if event.getIntegerValueField(.eventSourceUserData) == Self.syntheticMarker { return false }
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            shortcutKeyDown = false
            layoutChord = ModifierChordRecognizer(shortcut: layoutShortcut)
            emit(.reset, event)
            if type == .tapDisabledByTimeout, let tap = lock.withLock({ port }) {
                CGEvent.tapEnable(tap: tap, enable: true)
            } else {
                stop()
            }
            return false
        }
        if IsSecureEventInputEnabled() {
            shortcutKeyDown = false
            layoutChord = ModifierChordRecognizer(shortcut: layoutShortcut)
            emit(.reset, event)
            return false
        }
        let code = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        // Observe the separate layout gesture even when the current language
        // is not supported by automatic correction. Never consume modifiers.
        var modifiers: ModifierChordRecognizer.Modifiers = []
        if event.flags.contains(.maskControl) { modifiers.insert(.control) }
        if event.flags.contains(.maskShift) { modifiers.insert(.shift) }
        if event.flags.contains(.maskAlternate) { modifiers.insert(.option) }
        if !event.flags.intersection([.maskCommand, .maskSecondaryFn]).isEmpty { modifiers.insert(.other) }
        if layoutChord.process(modifiers: modifiers, otherInput: type != .flagsChanged), type == .flagsChanged {
            emit(.switchLayout, event)
            return false
        }
        if !lock.withLock({ sourceSupported }) {
            // Complete the release of a swallowed hotkey if the source changed mid-press.
            if type == .keyUp, shortcutKeyDown, code == shortcutKeyCode {
                shortcutKeyDown = false
                return true
            }
            return false
        }
        if let shortcutKeyCode, code == shortcutKeyCode {
            if type == .keyDown {
                if shortcutKeyDown { return true }
                let tabEligible = shortcut != .tab || lock.withLock { tabEligibleRevision == revision }
                if tabEligible, event.flags.intersection(Self.commandModifiers) == shortcutModifiers,
                   !event.flags.contains(.maskSecondaryFn) {
                    shortcutKeyDown = true
                    return true
                }
            } else if type == .keyUp, shortcutKeyDown {
                shortcutKeyDown = false
                emit(.shortcut, event)
                return true
            }
        }
        switch type {
        case .keyDown: emit(.keyDown, event)
        case .flagsChanged: emit(.flagsChanged, event)
        case .leftMouseDown, .rightMouseDown, .otherMouseDown: emit(.mouseDown, event)
        default: break
        }
        return false
    }

    private func emit(_ kind: Kind, _ event: CGEvent) {
        let next: UInt64? = lock.withLock {
            guard !stopped else { return nil }
            revision &+= 1
            tabEligibleRevision = nil
            return revision
        }
        guard let next else { return }
        onEvent(Event(kind: kind, code: kind == .reset ? 0 : UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode)),
                      flags: kind == .reset ? 0 : event.flags.rawValue,
                      timestamp: TimeInterval(event.timestamp) / 1_000_000_000,
                      revision: next, targetPID: Int32(truncatingIfNeeded: event.getIntegerValueField(.eventTargetUnixProcessID))))
    }
}
