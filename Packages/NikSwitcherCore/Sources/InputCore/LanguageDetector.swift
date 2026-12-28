import Foundation

/// A conservative, deterministic decision over two physical-layout candidates.
public struct LanguageDetector: Sendable {
    public enum Reason: Equatable, Sendable {
        case unsupportedWord
        case shortWord
        case knownOriginal
        case unknownAlternative
        case lowConfidence
    }

    public enum Decision: Equatable, Sendable {
        case keep(Reason)
        case correct
    }

    public struct Thresholds: Sendable {
        public let shortWordScore: Int
        public let longWordScore: Int
        public let punctuationScore: Int

        public init(shortWordScore: Int = 360, longWordScore: Int = 210, punctuationScore: Int = 250) {
            self.shortWordScore = shortWordScore
            self.longWordScore = longWordScore
            self.punctuationScore = punctuationScore
        }
    }

    private let lexicon: WordLexicon
    private let thresholds: Thresholds

    public init(lexicon: WordLexicon, thresholds: Thresholds = .init()) {
        self.lexicon = lexicon
        self.thresholds = thresholds
    }

    public func evaluate(original: String, alternative: String, source: KeyboardLanguage) -> Decision {
        guard original.count >= 3 else { return .keep(.shortWord) }
        guard original != alternative, original.count <= 64,
              original.count == alternative.count,
              Self.isWord(alternative, language: source.alternative),
              Self.isOrdinaryCase(alternative) else { return .keep(.unsupportedWord) }

        let hasLayoutPunctuation = !Self.isWord(original, language: source)
        if hasLayoutPunctuation {
            guard source == .english, Self.isEnglishLayoutCandidate(original) else {
                return .keep(.unsupportedWord)
            }
            // Normal punctuation and contractions must not make a known
            // English word look unknown. Treat familiar segments as evidence.
            let parts = original.lowercased().split { !$0.isLetter }
            if parts.contains(where: {
                guard let score = lexicon.score(of: String($0), language: .english) else { return false }
                return parts.count == 1 || ($0.count >= 3 && score >= 300)
            }) {
                return .keep(.knownOriginal)
            }
        }

        // A known original is always preserved. The first automatic model
        // does not guess among two plausible words.
        guard lexicon.score(of: original, language: source) == nil else {
            return .keep(.knownOriginal)
        }
        guard let alternativeScore = lexicon.score(of: alternative, language: source.alternative) else {
            return .keep(.unknownAlternative)
        }
        let normalThreshold = original.count <= 4 ? thresholds.shortWordScore : thresholds.longWordScore
        let threshold = hasLayoutPunctuation ? max(normalThreshold, thresholds.punctuationScore) : normalThreshold
        guard alternativeScore >= threshold else { return .keep(.lowConfidence) }
        return .correct
    }

    public static func isLayoutPunctuation(_ character: String) -> Bool {
        character.count == 1 && "[]{};:'\"<>,.`~".contains(character)
    }

    private static func isEnglishLayoutCandidate(_ word: String) -> Bool {
        let letters = "abcdefghijklmnopqrstuvwxyz"
        var containsLetter = false
        for character in word.lowercased() {
            if letters.contains(character) {
                containsLetter = true
            } else if !isLayoutPunctuation(String(character)) {
                return false
            }
        }
        return containsLetter
    }

    private static func isWord(_ word: String, language: KeyboardLanguage) -> Bool {
        let alphabet = language == .english
            ? "abcdefghijklmnopqrstuvwxyz"
            : "абвгдеёжзийклмнопрстуфхцчшщъыьэюя"
        return word.lowercased().unicodeScalars.allSatisfy {
            alphabet.unicodeScalars.contains($0)
        }
    }

    private static func isOrdinaryCase(_ word: String) -> Bool {
        if word == word.lowercased() { return true }
        // Preserve sentence capitalization; skip all-caps and mixed-case identifiers.
        guard let first = word.first, first.isUppercase else { return false }
        let rest = String(word.dropFirst())
        return rest == rest.lowercased()
    }
}
