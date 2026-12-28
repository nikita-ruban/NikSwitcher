import AppKit
import Carbon.HIToolbox
import CoreGraphics
import InputCore
import Observation
import OSLog

@MainActor
@Observable
final class InputCoordinator {
    private let layouts = LayoutService()
    private let permissions = PermissionService()
    private let executor = CorrectionExecutor()
    private let logger = Logger(subsystem: "com.nikitaruban.nikswitcher", category: "Input")
    private var pendingShortcut = false
    private(set) var shortcut: CorrectionShortcut = .doubleShift
    private var tap: KeyboardEventTap?
    private var recognizer = DoubleShiftRecognizer()
    private var token = TypedToken()
    private var observedPID: pid_t?
    private var trackedField: TextContext?
    private var lastRevision: UInt64 = 0
    private var activeSourceID: String?
    private var operation = false
    private var generation = 0
    private var undo: UndoRecord?
    private(set) var monitoring = false
    var isActiveOrStarting: Bool { tap != nil }
    private(set) var status = "Monitoring is off" {
        didSet {
            // Diagnostics record the stage only; never the typed or corrected text.
            if status != oldValue, status != "Ready" {
                logger.notice("Input status: \(self.status, privacy: .public)")
            }
        }
    }

    private struct UndoRecord {
        let original: String
        let replacement: String
        let originalSourceID: String
        let targetSourceID: String
        let context: TextContext
    }

    func setShortcut(_ shortcut: CorrectionShortcut) {
        guard self.shortcut != shortcut else { return }
        let wasActive = isActiveOrStarting
        if wasActive { stop() }
        self.shortcut = shortcut
        if wasActive { start() }
    }

    func start() {
        guard tap == nil else { return }
        let access = permissions.status()
        guard access.accessibility && access.inputMonitoring else {
            status = "Keyboard permissions required"
            return
        }
        reset()
        generation &+= 1
        let session = generation
        let eventTap = KeyboardEventTap(shortcut: shortcut,
                                        sourceSupported: layouts.currentSource()?.language != nil, onEvent: { [weak self] event in
            DispatchQueue.main.async { [weak self] in
                guard self?.generation == session else { return }
                self?.receive(event)
            }
        }, onStatus: { [weak self] enabled in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == session else { return }
                self.monitoring = enabled
                self.logger.info("Keyboard tap active: \(enabled, privacy: .public)")
                self.status = enabled ? "Ready" : "Keyboard monitor unavailable"
                if !enabled { self.reset(); self.tap = nil }
            }
        })
        tap = eventTap
        status = "Starting keyboard monitor…"
        eventTap.start()
    }

    func stop() {
        generation &+= 1
        tap?.stop()
        tap = nil
        monitoring = false
        reset()
        status = "Monitoring is off"
    }

    func inputSourceChanged() {
        let source = layouts.currentSource()
        let identifier = source?.identifier
        tap?.setSourceSupported(source?.language != nil)
        if !operation, identifier != activeSourceID {
            token.reset()
            pendingShortcut = false
            recognizer = DoubleShiftRecognizer()
            if identifier != undo?.targetSourceID { undo = nil }
        }
        activeSourceID = identifier
    }

    private func reset() {
        recognizer = DoubleShiftRecognizer()
        pendingShortcut = false
        token.reset()
        undo = nil
        observedPID = nil
        trackedField = nil
        activeSourceID = nil
        lastRevision = 0
    }

    private func receive(_ event: KeyboardEventTap.Event) {
        guard monitoring else { return }
        if lastRevision != 0 && event.revision != lastRevision + 1 {
            reset()
        }
        lastRevision = event.revision
        guard !operation else { return }
        guard event.kind != .reset, !IsSecureEventInputEnabled(), permissions.status().accessibility else {
            reset()
            status = "Protected or unavailable input"
            return
        }
        guard let frontmost = NSWorkspace.shared.frontmostApplication,
              frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier else { reset(); return }
        let pid = frontmost.processIdentifier
        if event.targetPID > 0 && event.targetPID != pid { reset(); return }
        if observedPID != pid { reset(); observedPID = pid; lastRevision = event.revision }
        guard let source = layouts.currentSource(), source.language != nil else {
            reset(); status = "Unsupported input source"; return
        }
        if activeSourceID != source.identifier {
            token.reset(); undo = nil; pendingShortcut = false; recognizer = DoubleShiftRecognizer()
            activeSourceID = source.identifier
        }
        if event.kind == .mouseDown {
            token.reset(); undo = nil; trackedField = nil; pendingShortcut = false; recognizer = DoubleShiftRecognizer(); return
        }
        let flags = CGEventFlags(rawValue: event.flags)
        if event.kind == .shortcut {
            recognizer = DoubleShiftRecognizer()
            pendingShortcut = !flags.intersection(KeyboardEventTap.commandModifiers).isEmpty
            if !pendingShortcut { beginCorrection(source: source, revision: event.revision) }
            return
        }
        if pendingShortcut {
            if event.kind == .flagsChanged {
                if flags.intersection(KeyboardEventTap.commandModifiers).isEmpty {
                    pendingShortcut = false
                    beginCorrection(source: source, revision: event.revision)
                }
                return
            }
            // Any other keystroke or context change cancels a held shortcut.
            pendingShortcut = false
        }
        if event.kind == .flagsChanged {
            if shortcut.usesDoubleShift, [UInt16(kVK_Shift), UInt16(kVK_RightShift)].contains(event.code),
               flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskSecondaryFn]).isEmpty {
                let gesture: DoubleShiftRecognizer.Event = flags.contains(.maskShift) ? .shiftDown : .shiftUp
                if recognizer.process(gesture, at: event.timestamp) {
                    beginCorrection(source: source, revision: event.revision)
                }
            } else {
                recognizer.process(.otherKey, at: event.timestamp)
            }
            return
        }
        recognizer.process(.otherKey, at: event.timestamp)
        undo = nil
        guard flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskSecondaryFn]).isEmpty else {
            token.invalidate(); return
        }
        // Confirm an accessible, non-secure editable field before retaining any keys.
        guard let field = TextContext.focused(allowSelection: true), field.pid == pid else {
            token.invalidate(); trackedField = nil; return
        }
        if field.selectionLength > 0 { token.reset() }
        if let trackedField, !field.sameField(as: trackedField) { token.reset() }
        trackedField = field
        if event.code == UInt16(kVK_Delete) { token.deleteLast(); return }
        var modifiers: KeyModifiers = []
        if flags.contains(.maskShift) { modifiers.insert(.shift) }
        if flags.contains(.maskAlphaShift) { modifiers.insert(.capsLock) }
        let key = PhysicalKey(code: event.code, modifiers: modifiers)
        guard let character = layouts.translate(key, in: source) else { token.invalidate(); return }
        token.append(key, translated: character, sourceID: source.identifier)
        status = "Ready"
    }

    private func beginCorrection(source: LayoutService.Source, revision: UInt64) {
        guard let tap, tap.latestRevision == revision, !operation else { return }
        let generation = self.generation
        let current: @MainActor () -> Bool = { [weak self, weak tap] in
            guard let self, let tap else { return false }
            return self.generation == generation && self.monitoring && tap.latestRevision == revision
        }
        logger.notice("Manual correction requested; buffered word: \(self.token.snapshot != nil, privacy: .public), undo available: \(self.undo != nil, privacy: .public)")
        let previousUndo = undo
        let snapshot = token.snapshot
        let emptyAtBoundary = token.isEmptyAtBoundary
        let originalField = trackedField
        token.reset()
        undo = nil
        operation = true
        // The callback has returned, and the correction shortcut has been released.
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.operation = false }
            guard current(), !IsSecureEventInputEnabled(),
                  let context = TextContext.focused(allowSelection: true, diagnose: true), self.observedPID == context.pid else {
                self.status = "No verified editable field"
                return
            }
            if let previousUndo {
                guard context.selectionLength == 0, context.sameField(as: previousUndo.context), context.caret == previousUndo.context.caret,
                      source.identifier == previousUndo.targetSourceID,
                      let destination = self.layouts.source(identifier: previousUndo.originalSourceID),
                      context.containsSuffix(previousUndo.replacement, requiringWordBoundary: true) else {
                    self.status = "Undo no longer available"; return
                }
                await self.apply(original: previousUndo.replacement, replacement: previousUndo.original,
                                 context: context, source: source, destination: destination, isUndo: true, isCurrent: current)
            } else if context.selectionLength > 0 {
                guard let visible = context.selectedWord(), let language = source.language,
                      let destination = self.layouts.source(for: language.alternative),
                      let converted = self.layouts.convertVisibleWord(visible.word, from: source, to: destination) else {
                    self.status = "Select one supported word"
                    return
                }
                self.logger.notice("Using explicitly selected word for manual correction")
                await self.apply(original: visible.word + visible.separator,
                                 replacement: converted + visible.separator, context: context,
                                 source: source, destination: destination, isUndo: false, isCurrent: current)
            } else if let snapshot, snapshot.sourceID == source.identifier,
                      let originalField, context.sameField(as: originalField),
                      let language = source.language,
                      let destination = self.layouts.source(for: language.alternative),
                      let original = LayoutConverter.convert(snapshot.keys, using: { self.layouts.translate($0, in: source) }),
                      original == snapshot.text,
                      let converted = LayoutConverter.convert(snapshot.keys, using: { self.layouts.translate($0, in: destination) }),
                      converted != original,
                      converted.unicodeScalars.allSatisfy({ CharacterSet.letters.contains($0) }),
                      converted.count == converted.utf16.count,
                      context.containsSuffix(snapshot.visibleText, requiringWordBoundary: true) {
                await self.apply(original: snapshot.visibleText, replacement: converted + snapshot.separator,
                                 context: context, source: source, destination: destination, isUndo: false, isCurrent: current)
            } else if let visible = context.wordBeforeCaret(),
                      let language = source.language,
                      let destination = self.layouts.source(for: language.alternative),
                      let converted = self.layouts.convertVisibleWord(visible.word, from: source, to: destination) {
                self.logger.notice("Using verified visible word for manual correction")
                await self.apply(original: visible.word + visible.separator,
                                 replacement: converted + visible.separator, context: context,
                                 source: source, destination: destination, isUndo: false, isCurrent: current)
            } else if emptyAtBoundary, let language = source.language,
                      let destination = self.layouts.source(for: language.alternative),
                      current(), self.layouts.select(destination) {
                self.activeSourceID = destination.identifier
                self.status = "Layout switched"
            } else {
                self.status = "Type a word in a supported text field first"
            }
        }
    }

    #if DEBUG
    /// One-shot integration probe for a scratch editor containing the fixed
    /// test fixture. It invokes the normal correction and undo path.
    func runIntegrationProbe() async {
        for _ in 0..<20 {
            if monitoring { break }
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard monitoring, let tap, let source = layouts.currentSource(),
              let language = source.language,
              let app = NSWorkspace.shared.frontmostApplication,
              ["com.apple.TextEdit", "com.google.Chrome"].contains(app.bundleIdentifier ?? ""),
              let context = TextContext.focused(allowSelection: true, diagnose: true),
              context.pid == app.processIdentifier else {
            logger.notice("Integration probe: test field or monitoring unavailable")
            return
        }
        let fixture = language == .english ? "ghbdtn" : "руддщ"
        let selected = context.matchesSelection(fixture, startingAt: context.caret)
        guard selected || context.containsSuffix(fixture, requiringWordBoundary: true) else {
            logger.notice("Integration probe: expected scratch fixture absent")
            return
        }

        // Do not touch the field if input occurred while checking the fixture.
        let revision = tap.latestRevision
        observedPID = context.pid
        activeSourceID = source.identifier
        trackedField = context
        token.reset()
        undo = nil
        logger.notice("Integration probe: starting correction")
        beginCorrection(source: source, revision: revision)
        for _ in 0..<50 {
            if !operation { break }
            try? await Task.sleep(for: .milliseconds(40))
        }
        guard let undo, !operation, tap.latestRevision == revision,
              let target = layouts.currentSource(), target.identifier == undo.targetSourceID,
              let field = TextContext.focused(), field.sameField(as: undo.context),
              field.caret == undo.context.caret, field.containsSuffix(undo.replacement) else {
            logger.notice("Integration probe: correction not confirmed")
            return
        }
        logger.notice("Integration probe: correction confirmed; starting undo")
        beginCorrection(source: target, revision: revision)
        for _ in 0..<50 {
            if !operation { break }
            try? await Task.sleep(for: .milliseconds(40))
        }
        if status == "Undone · ready" {
            logger.notice("Integration probe: correction and undo passed")
        } else {
            logger.notice("Integration probe: undo not confirmed")
        }
    }
    #endif

    private func apply(original: String, replacement: String, context: TextContext,
                       source: LayoutService.Source, destination: LayoutService.Source, isUndo: Bool,
                       isCurrent: @escaping @MainActor () -> Bool) async {
        status = "Correcting…"
        let outcome = await executor.replace(original: original, replacement: replacement, context: context, isCurrent: isCurrent)
        guard case .applied(let correctedContext) = outcome else {
            status = switch outcome {
            case .refused: "Correction skipped · context changed"
            case .uncertain: "Edit unconfirmed · check the field"
            case .applied: "Ready"
            }
            return
        }
        guard isCurrent(), layouts.currentSource()?.identifier == source.identifier, layouts.select(destination) else {
            // Revert only while the confirmed replacement is still at the original caret.
            if isCurrent() { _ = await executor.replace(original: replacement, replacement: original, context: correctedContext, isCurrent: isCurrent) }
            status = "Layout change failed · check the field"
            return
        }
        for _ in 0..<10 {
            guard isCurrent() else { status = "Correction finished · undo expired"; return }
            if layouts.currentSource()?.identifier == destination.identifier {
                activeSourceID = destination.identifier
                if !isUndo {
                    undo = UndoRecord(original: original, replacement: replacement, originalSourceID: source.identifier,
                                      targetSourceID: destination.identifier, context: correctedContext)
                }
                logger.info("Correction completed, undo: \(isUndo, privacy: .public)")
                status = isUndo ? "Undone · ready" : "Corrected · shortcut to undo"
                return
            }
            try? await Task.sleep(for: .milliseconds(12))
        }
        status = "Layout change unconfirmed · check the field"
    }
}
