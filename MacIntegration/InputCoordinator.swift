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
    private let detector: LanguageDetector?
    private(set) var automaticEnabled = false
    var automaticAvailable: Bool { detector != nil }
    private var preferredSources: [KeyboardLanguage: String] = [:]
    private var automaticGeneration = 0
    private let logger = Logger(subsystem: "com.nikitaruban.nikswitcher", category: "Input")
    private var pendingShortcut = false
    private(set) var shortcut: CorrectionShortcut = .doubleShift
    private(set) var layoutShortcut: LayoutSwitchShortcut = .disabled
    private var tap: KeyboardEventTap?
    private var recognizer = DoubleShiftRecognizer()
    private var token = TypedToken()
    private var observedWordCount = 0
    private var recentBoundaryWord = false
    private var recoveryBlocked = false
    private var lastAutomaticDiagnostic: String?
    private var observedPID: pid_t?
    private var trackedField: TextFieldIdentity?
    private var verifiedFields: [TextFieldIdentity] = []
    private var lastRevision: UInt64 = 0
    private var activeSourceID: String?
    private var operation = false
    private var generation = 0
    private var undo: UndoRecord?
    private var suppressed: SuppressedCorrection?
    private var precedingLanguage: KeyboardLanguage?
    private var pendingCorrection: PendingCorrection?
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

    private struct PendingCorrection {
        let original: String
        let alternative: String
        let sourceID: String
        let field: TextFieldIdentity
        let endCaret: Int?
        let wordCount: Int
        let hasConfidentWord: Bool
    }

    private struct SuppressedCorrection {
        let word: String
        let sourceID: String
        let context: TextContext
    }

    init() {
        do {
            let lexicon = try WordLexicon.loadBundled()
            detector = LanguageDetector(lexicon: lexicon)
            logger.notice("Automatic model loaded")
        } catch {
            detector = nil
            logger.error("Automatic model unavailable")
        }
    }

    func setAutomaticEnabled(_ enabled: Bool) {
        let enabled = enabled && automaticAvailable
        guard automaticEnabled != enabled else { return }
        automaticEnabled = enabled
        logger.notice("Automatic mode enabled: \(enabled, privacy: .public)")
        automaticGeneration &+= 1
        resetWord()
        trackedField = nil
        suppressed = nil
        clearLanguageContext()
    }

    private func clearLanguageContext() {
        precedingLanguage = nil
        pendingCorrection = nil
    }

    private func resetWord() {
        token.reset()
        recentBoundaryWord = false
        observedWordCount = 0
        recoveryBlocked = false
    }

    private func invalidateWord() {
        token.invalidate()
        recentBoundaryWord = false
        observedWordCount = 0
        recoveryBlocked = true
        pendingCorrection = nil
    }

    private func deferredCandidate(
        original: String, replacement: String, sourceID: String, field: TextFieldIdentity,
        endCaret: Int?, preceding: PendingCorrection?, confident: Bool
    ) -> PendingCorrection {
        if let preceding, preceding.sourceID == sourceID, preceding.field.sameField(as: field),
           preceding.wordCount < 3 {
            let combinedOriginal = preceding.original + " " + original
            let combinedReplacement = preceding.alternative + " " + replacement
            let adjacent = preceding.endCaret.flatMap { previous in
                endCaret.map { previous + original.utf16.count + 1 == $0 }
            } ?? true
            if adjacent, combinedOriginal.utf16.count < 65, combinedReplacement.utf16.count < 65 {
                return PendingCorrection(original: combinedOriginal, alternative: combinedReplacement,
                                         sourceID: sourceID, field: field, endCaret: endCaret,
                                         wordCount: preceding.wordCount + 1,
                                         hasConfidentWord: preceding.hasConfidentWord || confident)
            }
        }
        return PendingCorrection(original: original, alternative: replacement, sourceID: sourceID,
                                 field: field, endCaret: endCaret, wordCount: 1, hasConfidentWord: confident)
    }

    private func automaticDiagnostic(_ message: String) {
        #if DEBUG
        guard automaticEnabled, lastAutomaticDiagnostic != message else { return }
        lastAutomaticDiagnostic = message
        logger.notice("Automatic stage: \(message, privacy: .public)")
        #endif
    }

    private func destination(for language: KeyboardLanguage) -> LayoutService.Source? {
        if let identifier = preferredSources[language],
           let source = layouts.source(identifier: identifier), source.language == language {
            return source
        }
        return layouts.source(for: language)
    }

    func setShortcut(_ shortcut: CorrectionShortcut) {
        guard self.shortcut != shortcut else { return }
        let wasActive = isActiveOrStarting
        if wasActive { stop() }
        self.shortcut = shortcut
        if wasActive { start() }
    }

    func setLayoutShortcut(_ shortcut: LayoutSwitchShortcut) {
        guard layoutShortcut != shortcut else { return }
        let wasActive = isActiveOrStarting
        if wasActive { stop() }
        layoutShortcut = shortcut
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
        let eventTap = KeyboardEventTap(shortcut: shortcut, layoutShortcut: layoutShortcut,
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
        verifiedFields.removeAll()
        status = "Monitoring is off"
    }

    func foregroundChanged() {
        guard shortcut == .tab, let tap,
              NSWorkspace.shared.frontmostApplication?.processIdentifier != observedPID else { return }
        tap.setTabEligible(false, revision: tap.latestRevision)
        if !operation { reset() }
    }

    func inputSourceChanged() {
        let source = layouts.currentSource()
        let identifier = source?.identifier
        tap?.setSourceSupported(source?.language != nil)
        if let source, let language = source.language { preferredSources[language] = source.identifier }
        if !operation, identifier != activeSourceID {
            if let tap { tap.setTabEligible(false, revision: tap.latestRevision) }
            resetWord()
            pendingShortcut = false
            recognizer = DoubleShiftRecognizer()
            if identifier != undo?.targetSourceID { undo = nil }
            suppressed = nil
            clearLanguageContext()
        }
        activeSourceID = identifier
    }

    private func reset() {
        recognizer = DoubleShiftRecognizer()
        pendingShortcut = false
        resetWord()
        undo = nil
        suppressed = nil
        clearLanguageContext()
        observedPID = nil
        trackedField = nil
        activeSourceID = nil
        lastRevision = 0
    }

    private func refreshTabEligibility(revision: UInt64) {
        guard shortcut == .tab, let tap else { return }
        let eligible = !operation && (undo != nil || (trackedField != nil &&
            (token.snapshot != nil || recentBoundaryWord || (!recoveryBlocked && observedWordCount > 0))))
        tap.setTabEligible(eligible, revision: revision)
    }

    private func receive(_ event: KeyboardEventTap.Event) {
        guard monitoring else { return }
        if lastRevision != 0 && event.revision != lastRevision + 1 {
            reset()
        }
        lastRevision = event.revision
        defer { refreshTabEligibility(revision: event.revision) }
        guard !operation else {
            // The event still reaches its editor. Its revision invalidates any
            // pending transaction; do not retain a partial subsequent word.
            invalidateWord()
            return
        }
        guard event.kind != .reset, !IsSecureEventInputEnabled(), permissions.status().accessibility else {
            reset()
            status = "Protected or unavailable input"
            return
        }
        if event.kind == .switchLayout {
            // This gesture changes the source only. It never edits the text
            // or depends on a focused text field or EN/RU support.
            reset()
            lastRevision = event.revision
            status = layouts.selectNextKeyboardLayout() ? "Layout switched" : "Layout change failed"
            return
        }
        guard let frontmost = NSWorkspace.shared.frontmostApplication,
              frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier else { reset(); return }
        let pid = frontmost.processIdentifier
        // The session tap may label physical events with a system process.
        // Reject only a genuinely different regular app; verify the focused
        // field and exact visible word before every edit.
        if event.targetPID > 0, event.targetPID != pid,
           let target = NSRunningApplication(processIdentifier: event.targetPID),
           target.activationPolicy == .regular {
            automaticDiagnostic("event intended for another app")
            reset()
            return
        }
        if observedPID != pid { reset(); observedPID = pid; lastRevision = event.revision }
        guard let source = layouts.currentSource(), let language = source.language else {
            reset(); status = "Unsupported input source"; return
        }
        preferredSources[language] = source.identifier
        if activeSourceID != source.identifier {
            resetWord(); clearLanguageContext(); undo = nil; suppressed = nil; pendingShortcut = false; recognizer = DoubleShiftRecognizer()
            activeSourceID = source.identifier
        }
        if event.kind == .mouseDown {
            resetWord(); clearLanguageContext(); undo = nil; suppressed = nil; trackedField = nil; pendingShortcut = false; recognizer = DoubleShiftRecognizer(); return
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
            invalidateWord(); return
        }
        // Confirm an accessible, non-secure editable field before retaining any keys.
        guard let field = TextContext.focusedField(), field.pid == pid else {
            automaticDiagnostic("focused text field unavailable")
            invalidateWord(); trackedField = nil; return
        }
        if let trackedField, !field.sameField(as: trackedField) { resetWord(); clearLanguageContext(); suppressed = nil }
        trackedField = field
        if event.code == UInt16(kVK_Delete) {
            recentBoundaryWord = false
            pendingCorrection = nil
            token.deleteLast()
            if observedWordCount > 0 { observedWordCount -= 1 } else { recoveryBlocked = true }
            return
        }
        var modifiers: KeyModifiers = []
        if flags.contains(.maskShift) { modifiers.insert(.shift) }
        if flags.contains(.maskAlphaShift) { modifiers.insert(.capsLock) }
        let key = PhysicalKey(code: event.code, modifiers: modifiers)
        guard let character = layouts.translate(key, in: source) else { invalidateWord(); return }
        let isWordCharacter = character.utf16.count == 1 &&
            (character.unicodeScalars.allSatisfy { CharacterSet.letters.contains($0) }
                || (language == .english && LanguageDetector.isLayoutPunctuation(character)))
        if character == " " {
            token.append(key, translated: character, sourceID: source.identifier)
            let count = observedWordCount
            let snapshot = token.snapshot
            let suppression = suppressed
            suppressed = nil
            let precedingCorrection = pendingCorrection
            pendingCorrection = nil
            let eligible = !recoveryBlocked && count >= 1 && count <= 64
            recentBoundaryWord = eligible
            observedWordCount = 0
            recoveryBlocked = false
            if eligible {
                beginAutomatic(snapshot: snapshot, observedCount: count, field: field, source: source,
                               revision: event.revision, suppression: suppression,
                               precedingCorrection: precedingCorrection)
            } else {
                automaticDiagnostic("boundary without eligible word")
            }
        } else if isWordCharacter {
            recentBoundaryWord = false
            // Recover at a confirmed fresh document/selection after Cmd-A,
            // deletion or an earlier navigation command invalidated the token.
            if recoveryBlocked, observedWordCount == 0,
               let context = TextContext.context(for: field, allowSelection: true),
               context.selectionLength > 0 || context.caret == 0
                   || (context.caret == character.utf16.count && context.containsSuffix(character)) {
                resetWord()
            }
            if observedWordCount < 65 { observedWordCount += 1 }
            token.append(key, translated: character, sourceID: source.identifier,
                         allowLayoutPunctuation: language == .english)
        } else {
            invalidateWord()
        }
        status = "Ready"
    }

    private func beginAutomatic(
        snapshot: TypedToken.Snapshot?, observedCount: Int, field: TextFieldIdentity, source: LayoutService.Source,
        revision: UInt64, suppression: SuppressedCorrection?,
        precedingCorrection: PendingCorrection? = nil
    ) {
        guard automaticEnabled, let detector, let tap, tap.latestRevision == revision, !operation,
              let language = source.language, let destination = destination(for: language.alternative) else { return }

        let started = ContinuousClock.now
        let languageContext = precedingLanguage
        var physical: (original: String, alternative: String, switchesLayout: Bool, repairPreviousOnly: Bool)?
        if let snapshot, snapshot.sourceID == source.identifier, snapshot.separator == " ",
           snapshot.text.count == observedCount,
           let original = LayoutConverter.convert(snapshot.keys, using: { layouts.translate($0, in: source) }),
           original == snapshot.text,
           let alternative = LayoutConverter.convert(snapshot.keys, using: { layouts.translate($0, in: destination) }) {
            let decision = detector.evaluate(original: original, alternative: alternative, source: language,
                                             precedingLanguage: languageContext)
            if let replacement = decision.replacement(for: alternative) {
                physical = (original, replacement, decision.switchesLayout, false)
                if decision.switchesLayout {
                    // If typing supersedes an unstarted edit, retain only the
                    // bounded candidate and verify it with the next word.
                    pendingCorrection = deferredCandidate(original: original, replacement: replacement,
                        sourceID: source.identifier, field: field, endCaret: nil, preceding: precedingCorrection, confident: true)
                }
            } else if decision == .deferShort {
                pendingCorrection = deferredCandidate(original: original, replacement: alternative,
                    sourceID: source.identifier, field: field, endCaret: nil, preceding: precedingCorrection, confident: false)
                automaticDiagnostic("short word awaiting context")
                return
            } else {
                let confident = detector.contextLanguage(for: original, source: language)
                if let confident { precedingLanguage = confident }
                if confident == language, let precedingCorrection,
                   precedingCorrection.hasConfidentWord, precedingCorrection.sourceID == source.identifier,
                   precedingCorrection.field.sameField(as: field) {
                    // A previous confident layout error missed its window.
                    // Preserve the new correctly typed word and repair only the
                    // verified previous text, without changing the new language.
                    physical = (original, original, false, true)
                } else {
                    automaticDiagnostic("classifier preserved original")
                    return
                }
            }
        }

        let alreadyVerified = verifiedFields.contains { $0.sameField(as: field) }
        guard TextContext.supportsAutomaticCorrection(in: field, previouslyVerified: alreadyVerified),
              tap.latestRevision == revision else {
            automaticDiagnostic("field unavailable or event superseded")
            return
        }

        let generation = self.generation
        let automaticGeneration = self.automaticGeneration
        let current: @MainActor () -> Bool = { [weak self, weak tap] in
            guard let self, let tap else { return false }
            return self.generation == generation && self.automaticGeneration == automaticGeneration
                && self.automaticEnabled && self.monitoring && tap.latestRevision == revision
        }

        // The physical space is never swallowed. When a physical snapshot was
        // invalidated by AX timing, allow a bounded visible-word recovery only
        // if its exact length equals the observed uninterrupted key count.
        Task { @MainActor [weak self] in
            guard let self else { return }
            var confirmed: (context: TextContext, original: String, alternative: String, switchesLayout: Bool, repairPreviousOnly: Bool)?
            for _ in 0..<8 {
                guard current(), !IsSecureEventInputEnabled(),
                      self.layouts.currentSource()?.identifier == source.identifier else {
                    self.automaticDiagnostic("boundary superseded")
                    return
                }
                if let context = TextContext.focused(), context.sameField(as: field) {
                    if let physical,
                       context.containsSuffix(physical.original + " ", requiringWordBoundary: true) {
                        confirmed = (context, physical.original, physical.alternative, physical.switchesLayout, physical.repairPreviousOnly)
                        break
                    }
                    // Editors may capitalize a word on space. Accept only the
                    // same letters in a different case when physical keys are known.
                    if let visible = context.wordBeforeCaret(allowLayoutPunctuation: language == .english),
                       visible.separator == " ", visible.word.count == observedCount,
                       physical.map({ $0.original.lowercased() == visible.word.lowercased() }) ?? true,
                       !visible.word.isEmpty {
                        let alternative = self.layouts.convertVisibleWord(visible.word, from: source, to: destination) ?? visible.word
                        let decision = detector.evaluate(original: visible.word, alternative: alternative, source: language,
                                                         precedingLanguage: languageContext)
                        if let replacement = decision.replacement(for: alternative) {
                            confirmed = (context, visible.word, replacement, decision.switchesLayout, false)
                            self.automaticDiagnostic("verified visible word recovered")
                            break
                        }
                        if decision == .deferShort {
                            self.pendingCorrection = self.deferredCandidate(original: visible.word, replacement: alternative,
                                sourceID: source.identifier, field: field, endCaret: context.caret,
                                preceding: precedingCorrection, confident: false)
                            self.automaticDiagnostic("short word awaiting context")
                            return
                        }
                        let confident = detector.contextLanguage(for: visible.word, source: language)
                        if let confident { self.precedingLanguage = confident }
                        if confident == language, let precedingCorrection,
                           precedingCorrection.hasConfidentWord, precedingCorrection.sourceID == source.identifier,
                           precedingCorrection.field.sameField(as: field) {
                            confirmed = (context, visible.word, visible.word, false, true)
                            break
                        }
                        self.automaticDiagnostic("classifier preserved verified word")
                        return
                    }
                }
                try? await Task.sleep(for: .milliseconds(5))
            }
            guard let result = confirmed, current(), !self.operation else {
                self.automaticDiagnostic("word or separator unconfirmed")
                return
            }
            if let suppression, suppression.sourceID == source.identifier,
               suppression.context.sameField(as: field),
               suppression.word == result.original.lowercased() { return }

            var original = result.original + " "
            var replacement = result.alternative + " "
            if (result.switchesLayout || result.repairPreviousOnly), let precedingCorrection,
               precedingCorrection.sourceID == source.identifier,
               result.context.sameField(as: precedingCorrection.field),
               precedingCorrection.endCaret.map({ $0 + original.utf16.count == result.context.caret }) ?? true {
                let combinedOriginal = precedingCorrection.original + " " + original
                let combinedReplacement = precedingCorrection.alternative + " " + replacement
                if combinedOriginal.utf16.count <= 65, combinedReplacement.utf16.count <= 65,
                   result.context.containsSuffix(combinedOriginal, requiringWordBoundary: true) {
                    original = combinedOriginal
                    replacement = combinedReplacement
                    self.automaticDiagnostic("deferred word confirmed by following word")
                }
            }

            guard original != replacement else { return }
            self.operation = true
            defer { self.operation = false; self.refreshTabEligibility(revision: revision) }
            self.resetWord()
            self.pendingCorrection = nil
            self.undo = nil
            self.logger.notice("Automatic correction accepted")
            let target = result.switchesLayout ? destination : source
            await self.apply(original: original, replacement: replacement,
                             context: result.context, source: source, destination: target,
                             isUndo: false, automatic: true, isCurrent: current)
            if self.undo != nil {
                let elapsed = started.duration(to: .now)
                let milliseconds = Double(elapsed.components.seconds) * 1000
                    + Double(elapsed.components.attoseconds) / 1e15
                self.logger.notice("Automatic correction completed in \(milliseconds, privacy: .public) ms")
            }
        }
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
        let requiresTrackedField = shortcut == .tab
        resetWord()
        pendingCorrection = nil
        undo = nil
        operation = true
        // The callback has returned, and the correction shortcut has been released.
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.operation = false; self.refreshTabEligibility(revision: revision) }
            guard current(), !IsSecureEventInputEnabled(),
                  let context = TextContext.focused(allowSelection: true, diagnose: true), self.observedPID == context.pid else {
                self.status = "No verified editable field"
                return
            }
            if requiresTrackedField, previousUndo == nil,
               originalField.map({ context.sameField(as: $0) }) != true {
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
                guard let visible = context.selectedWord(allowLayoutPunctuation: source.language == .english), let language = source.language,
                      let destination = self.destination(for: language.alternative),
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
                      let destination = self.destination(for: language.alternative),
                      let original = LayoutConverter.convert(snapshot.keys, using: { self.layouts.translate($0, in: source) }),
                      original == snapshot.text,
                      let converted = LayoutConverter.convert(snapshot.keys, using: { self.layouts.translate($0, in: destination) }),
                      converted != original,
                      converted.unicodeScalars.allSatisfy({ CharacterSet.letters.contains($0) }),
                      converted.count == converted.utf16.count,
                      context.containsSuffix(snapshot.visibleText, requiringWordBoundary: true) {
                await self.apply(original: snapshot.visibleText, replacement: converted + snapshot.separator,
                                 context: context, source: source, destination: destination, isUndo: false, isCurrent: current)
            } else if let visible = context.wordBeforeCaret(allowLayoutPunctuation: source.language == .english),
                      let language = source.language,
                      let destination = self.destination(for: language.alternative),
                      let converted = self.layouts.convertVisibleWord(visible.word, from: source, to: destination) {
                self.logger.notice("Using verified visible word for manual correction")
                await self.apply(original: visible.word + visible.separator,
                                 replacement: converted + visible.separator, context: context,
                                 source: source, destination: destination, isUndo: false, isCurrent: current)
            } else if !requiresTrackedField, emptyAtBoundary, let language = source.language,
                      let destination = self.destination(for: language.alternative),
                      current(), self.layouts.select(destination) {
                self.activeSourceID = destination.identifier
                self.status = "Layout switched"
            } else {
                self.status = "Type a word in a supported text field first"
            }
        }
    }

    #if DEBUG
    enum ProbeScenario: Equatable {
        case standard
        case shortContext
        case marketing
        case brandAlias
    }

    /// One-shot integration probe for a scratch editor containing a fixed
    /// test fixture. It invokes the normal correction and undo path.
    func runIntegrationProbe(automatic: Bool = false, scenario: ProbeScenario = .standard) async {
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
        let revision = tap.latestRevision
        let fixture: String
        let prefix: String
        let expectedReplacement: String
        let codes: [Int]
        let shifted: Set<Int>
        switch scenario {
        case .standard:
            fixture = language == .english ? "ghbdtn" : "руддщ"
            expectedReplacement = language == .english ? "привет" : "hello"
            prefix = ""
            codes = language == .english
                ? [kVK_ANSI_G, kVK_ANSI_H, kVK_ANSI_B, kVK_ANSI_D, kVK_ANSI_T, kVK_ANSI_N]
                : [kVK_ANSI_H, kVK_ANSI_E, kVK_ANSI_L, kVK_ANSI_L, kVK_ANSI_O]
            shifted = []
        case .shortContext:
            guard automatic, language == .english else { return }
            fixture = "vj;tn"
            prefix = "b "
            expectedReplacement = "и может"
            codes = [kVK_ANSI_V, kVK_ANSI_J, kVK_ANSI_Semicolon, kVK_ANSI_T, kVK_ANSI_N]
            shifted = []
        case .marketing:
            guard automatic, language == .russian else { return }
            fixture = "СЕК"
            prefix = ""
            expectedReplacement = "CTR"
            codes = [kVK_ANSI_C, kVK_ANSI_T, kVK_ANSI_R]
            shifted = [0, 1, 2]
        case .brandAlias:
            guard automatic, language == .russian else { return }
            fixture = "Пщщпдду"
            prefix = ""
            expectedReplacement = "Google"
            codes = [kVK_ANSI_G, kVK_ANSI_O, kVK_ANSI_O, kVK_ANSI_G, kVK_ANSI_L, kVK_ANSI_L, kVK_ANSI_E]
            shifted = [0]
        }
        let expectedOriginal = prefix + fixture + (automatic ? " " : "")
        let expectedResult = expectedReplacement + (automatic ? " " : "")
        let selected = context.matchesSelection(fixture, startingAt: context.caret)
        if automatic {
            guard automaticEnabled, context.containsSuffix(expectedOriginal, requiringWordBoundary: true),
                  let field = TextContext.focusedField(), context.sameField(as: field) else {
                logger.notice("Automatic probe: expected scratch word and space absent")
                return
            }
            var fixtureToken = TypedToken()
            for (index, code) in codes.enumerated() {
                let key = PhysicalKey(code: UInt16(code), modifiers: shifted.contains(index) ? .shift : [])
                guard let text = layouts.translate(key, in: source) else { return }
                fixtureToken.append(key, translated: text, sourceID: source.identifier,
                                    allowLayoutPunctuation: language == .english)
            }
            fixtureToken.append(PhysicalKey(code: UInt16(kVK_Space)), translated: " ", sourceID: source.identifier)
            guard let snapshot = fixtureToken.snapshot, snapshot.visibleText == fixture + " ",
                  tap.latestRevision == revision else { return }
            observedPID = context.pid
            activeSourceID = source.identifier
            trackedField = field
            token = fixtureToken
            undo = nil
            clearLanguageContext()
            var precedingShort: PendingCorrection?
            if scenario == .shortContext {
                guard detector?.evaluate(original: "b", alternative: "и", source: .english) == .deferShort else { return }
                precedingShort = PendingCorrection(original: "b", alternative: "и", sourceID: source.identifier,
                                                  field: field, endCaret: context.caret - snapshot.visibleText.utf16.count,
                                                  wordCount: 1, hasConfidentWord: false)
            }
            logger.notice("Automatic probe: starting correction")
            beginAutomatic(snapshot: snapshot, observedCount: snapshot.text.count, field: field,
                           source: source, revision: revision, suppression: nil,
                           precedingCorrection: precedingShort)
            // beginAutomatic waits asynchronously for the delivered separator.
            for _ in 0..<20 {
                if operation || undo != nil { break }
                try? await Task.sleep(for: .milliseconds(20))
            }
        } else {
            guard selected || context.containsSuffix(fixture, requiringWordBoundary: true),
                  tap.latestRevision == revision else {
                logger.notice("Integration probe: expected scratch fixture absent")
                return
            }
            observedPID = context.pid
            activeSourceID = source.identifier
            trackedField = TextContext.focusedField()
            token.reset()
            undo = nil
            logger.notice("Integration probe: starting correction")
            beginCorrection(source: source, revision: revision)
        }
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
        let expectedMatch = undo.original == expectedOriginal && undo.replacement == expectedResult
        logger.notice("Integration probe: expected corrected text matched: \(expectedMatch, privacy: .public)")
        logger.notice("Integration probe: correction confirmed; starting undo")
        beginCorrection(source: target, revision: revision)
        for _ in 0..<50 {
            if !operation { break }
            try? await Task.sleep(for: .milliseconds(40))
        }
        if status == "Undone · ready", expectedMatch {
            logger.notice("Integration probe: correction and undo passed")
        } else {
            logger.notice("Integration probe: undo not confirmed")
        }
    }
    #endif

    private func apply(original: String, replacement: String, context: TextContext,
                       source: LayoutService.Source, destination: LayoutService.Source, isUndo: Bool,
                       automatic: Bool = false,
                       isCurrent: @escaping @MainActor () -> Bool) async {
        status = "Correcting…"
        let outcome = await executor.replace(original: original, replacement: replacement, context: context,
                                             preferDirect: automatic, isCurrent: isCurrent)
        guard case .applied(let correctedContext) = outcome else {
            status = switch outcome {
            case .refused: "Correction skipped · context changed"
            case .uncertain: "Edit unconfirmed · check the field"
            case .applied: "Ready"
            }
            return
        }
        let verified = TextFieldIdentity(element: correctedContext.element, pid: correctedContext.pid,
                                         bundleIdentifier: NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "")
        if !verifiedFields.contains(where: { $0.sameField(as: verified) }) {
            if verifiedFields.count >= 8 { verifiedFields.removeFirst() }
            verifiedFields.append(verified)
        }
        guard isCurrent(), layouts.currentSource()?.identifier == source.identifier,
              source.identifier == destination.identifier || layouts.select(destination) else {
            // Revert only while the confirmed replacement is still at the original caret.
            if isCurrent() { _ = await executor.replace(original: replacement, replacement: original, context: correctedContext, isCurrent: isCurrent) }
            status = "Layout change failed · check the field"
            return
        }
        for _ in 0..<10 {
            guard isCurrent() else { status = "Correction finished · undo expired"; return }
            if layouts.currentSource()?.identifier == destination.identifier {
                activeSourceID = destination.identifier
                if isUndo {
                    precedingLanguage = destination.language
                    pendingCorrection = nil
                    suppressed = SuppressedCorrection(word: replacement.trimmingCharacters(in: .whitespaces).lowercased(),
                                                        sourceID: destination.identifier, context: correctedContext)
                } else {
                    let lastWord = replacement.split(whereSeparator: \.isWhitespace).last.map(String.init) ?? replacement
                    if detector?.isNeutralTerm(lastWord) != true {
                        precedingLanguage = destination.language
                    }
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
