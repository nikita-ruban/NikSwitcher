import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// Read-only session tap on a separate run loop. It passes every event through.
/// The callback captures only physical key information, never Unicode text.
final class KeyboardEventTap: @unchecked Sendable {
    enum Kind: Sendable { case keyDown, flagsChanged, mouseDown, reset }
    struct Event: Sendable {
        let kind: Kind
        let code: UInt16
        let flags: UInt64
        let timestamp: TimeInterval
        let revision: UInt64
        let targetPID: Int32
    }

    static let syntheticMarker: Int64 = 0x4E_49_4B_53_57

    private let lock = NSLock()
    private var revision: UInt64 = 0
    private var runLoop: CFRunLoop?
    private var port: CFMachPort?
    private var stopped = false
    private let onEvent: @Sendable (Event) -> Void
    private let onStatus: @Sendable (Bool) -> Void

    init(onEvent: @escaping @Sendable (Event) -> Void, onStatus: @escaping @Sendable (Bool) -> Void) {
        self.onEvent = onEvent
        self.onStatus = onStatus
    }

    var latestRevision: UInt64 { lock.withLock { revision } }

    func start() {
        Thread.detachNewThread { [self] in run() }
    }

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
        let observed: [CGEventType] = [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = observed.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
            eventsOfInterest: mask, callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                Unmanaged<KeyboardEventTap>.fromOpaque(context).takeUnretainedValue().receive(type, event)
                return Unmanaged.passUnretained(event)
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

    private func receive(_ type: CGEventType, _ event: CGEvent) {
        if event.getIntegerValueField(.eventSourceUserData) == Self.syntheticMarker { return }
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            emit(.reset, event)
            if type == .tapDisabledByTimeout, let tap = lock.withLock({ port }) {
                CGEvent.tapEnable(tap: tap, enable: true)
            } else {
                // A user-disabled tap stays disabled until explicitly restarted.
                stop()
            }
            return
        }
        if IsSecureEventInputEnabled() { emit(.reset, event); return }
        switch type {
        case .keyDown: emit(.keyDown, event)
        case .flagsChanged: emit(.flagsChanged, event)
        case .leftMouseDown, .rightMouseDown, .otherMouseDown: emit(.mouseDown, event)
        default: break
        }
    }

    private func emit(_ kind: Kind, _ event: CGEvent) {
        let next: UInt64? = lock.withLock {
            guard !stopped else { return nil }
            revision &+= 1
            return revision
        }
        guard let next else { return }
        onEvent(Event(kind: kind, code: kind == .reset ? 0 : UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode)),
                      flags: kind == .reset ? 0 : event.flags.rawValue,
                      timestamp: TimeInterval(event.timestamp) / 1_000_000_000,
                      revision: next, targetPID: Int32(truncatingIfNeeded: event.getIntegerValueField(.eventTargetUnixProcessID))))
    }
}
