import Foundation

/// A short physical-key buffer for one word and, optionally, one following space.
/// It deliberately refuses punctuation, composition and ambiguous deletions.
public struct TypedToken: Equatable, Sendable {
    public struct Snapshot: Equatable, Sendable {
        public let keys: [PhysicalKey]
        public let text: String
        public let separator: String
        public let sourceID: String

        public var visibleText: String { text + separator }
    }

    private var keys: [PhysicalKey] = []
    private var text = ""
    private var separator = ""
    private var sourceID: String?
    private var blockedUntilBoundary = false
    private let maximumLength = 64

    public init() {}

    public var isEmptyAtBoundary: Bool { !blockedUntilBoundary && keys.isEmpty }

    public var snapshot: Snapshot? {
        guard !blockedUntilBoundary, let sourceID, !keys.isEmpty else { return nil }
        return Snapshot(keys: keys, text: text, separator: separator, sourceID: sourceID)
    }

    /// Invalidate a possibly partial word. Resume only after a word boundary.
    public mutating func invalidate() {
        clear()
        blockedUntilBoundary = true
    }

    /// A known new input context starts with an empty buffer; the executor still
    /// confirms the actual preceding text and word boundary before modifying it.
    public mutating func reset() {
        clear()
        blockedUntilBoundary = false
    }

    public mutating func append(
        _ key: PhysicalKey, translated: String, sourceID: String, allowLayoutPunctuation: Bool = false
    ) {
        if self.sourceID != nil && self.sourceID != sourceID { invalidate() }
        if translated == " " {
            if blockedUntilBoundary { reset(); return }
            guard !keys.isEmpty, separator.isEmpty else { reset(); return }
            separator = " "
            return
        }
        guard !blockedUntilBoundary else { return }
        guard translated.count == 1, translated.utf16.count == 1,
              translated.unicodeScalars.allSatisfy({ CharacterSet.letters.contains($0) })
                || (allowLayoutPunctuation && LanguageDetector.isLayoutPunctuation(translated)) else {
            invalidate()
            return
        }
        if !separator.isEmpty { reset() }
        guard keys.count < maximumLength else { invalidate(); return }
        self.sourceID = sourceID
        keys.append(key)
        text += translated
    }

    public mutating func deleteLast() {
        guard !blockedUntilBoundary else { return }
        if !separator.isEmpty { separator = ""; return }
        guard !keys.isEmpty else { invalidate(); return }
        keys.removeLast()
        text.removeLast()
        // If a deletion crosses the start of our observed word, we cannot
        // reconstruct the preceding word from physical keys.
        if keys.isEmpty { invalidate() }
    }

    private mutating func clear() {
        keys.removeAll(keepingCapacity: false)
        text = ""
        separator = ""
        sourceID = nil
    }
}
