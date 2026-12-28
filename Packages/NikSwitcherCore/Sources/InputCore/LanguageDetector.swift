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
        case correctAs(String)
        case correctSpelling(String)
        case deferShort

        public func replacement(for alternative: String) -> String? {
            switch self {
            case .correct: return alternative
            case .correctAs(let word), .correctSpelling(let word): return word
            case .keep, .deferShort: return nil
            }
        }

        public var switchesLayout: Bool {
            switch self {
            case .correct, .correctAs: return true
            default: return false
            }
        }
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

    private static let englishShortWords: Set<String> = [
        "a", "i", "an", "as", "at", "be", "by", "do", "go", "he", "hi", "if", "in",
        "is", "it", "me", "my", "no", "of", "oh", "ok", "on", "or", "so", "to", "up", "us", "we", "ad"
    ]
    private static let russianShortWords: Set<String> = [
        "а", "в", "и", "к", "о", "с", "у", "я", "ах", "бы", "во", "вы", "да", "до",
        "её", "ее", "ей", "за", "же", "из", "им", "их", "ко", "ли", "мы", "на", "не",
        "ни", "но", "ну", "об", "ой", "он", "от", "по", "со", "то", "ты", "уж", "эх"
    ]

    // Explicit, language-neutral vocabulary for common advertising terms.
    private static let marketingTerms: Set<String> = ["google", "linkedin", "ads", "ctr", "roi", "ltv"]
    private static let marketingAcronyms: Set<String> = ["CTR", "ROI", "LTV"]

    private let lexicon: WordLexicon
    private let thresholds: Thresholds

    public init(lexicon: WordLexicon, thresholds: Thresholds = .init()) {
        self.lexicon = lexicon
        self.thresholds = thresholds
    }

    public func evaluate(
        original: String, alternative: String, source: KeyboardLanguage,
        precedingLanguage: KeyboardLanguage? = nil
    ) -> Decision {
        guard !original.isEmpty, original.count <= 64, original.count == alternative.count else {
            return .keep(.unsupportedWord)
        }
        if original.count >= 3, Self.isWord(original, language: source),
           Self.isOrdinaryCase(original),
           let corrected = TypingCorrections.explicit(original, language: source) {
            return .correctSpelling(corrected)
        }
        guard original != alternative, Self.isWord(alternative, language: source.alternative) else {
            return inferredSpelling(original: original, alternative: alternative, source: source,
                                    precedingLanguage: precedingLanguage) ?? .keep(.unsupportedWord)
        }

        if original.count <= 2 {
            return evaluateShort(original: original, alternative: alternative, source: source,
                                 precedingLanguage: precedingLanguage)
        }

        // Exact domain terms are allowed even with mixed capitalization. A
        // recognized English acronym is intentional, including the case in
        // which its Cyrillic key sequence is itself a known word.
        if source == .russian {
            if Self.marketingAcronyms.contains(alternative) { return .correct }
            if alternative.lowercased() == "googlle" {
                return .correctAs(Self.preserveCase(of: alternative, in: "Google"))
            }
            if Self.marketingTerms.contains(alternative.lowercased()),
               lexicon.score(of: original, language: source) == nil {
                return .correct
            }
        }
        if source == .english, Self.marketingTerms.contains(original.lowercased()) {
            return .keep(.knownOriginal)
        }

        guard Self.isOrdinaryCase(alternative) else { return .keep(.unsupportedWord) }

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
        if let corrected = TypingCorrections.explicit(alternative, language: source.alternative) {
            return .correctAs(corrected)
        }
        guard let alternativeScore = lexicon.score(of: alternative, language: source.alternative) else {
            return inferredSpelling(original: original, alternative: alternative, source: source,
                                    precedingLanguage: precedingLanguage) ?? .keep(.unknownAlternative)
        }
        let normalThreshold = original.count <= 4 ? thresholds.shortWordScore : thresholds.longWordScore
        let threshold = hasLayoutPunctuation ? max(normalThreshold, thresholds.punctuationScore) : normalThreshold
        guard alternativeScore >= threshold else { return .keep(.lowConfidence) }
        return .correct
    }

    /// Only strong ordinary words influence context. Brand names and common
    /// acronyms stay neutral so an English term inside Russian prose does not
    /// erase the surrounding language.
    public func isNeutralTerm(_ word: String) -> Bool {
        Self.marketingTerms.contains(word.lowercased())
    }

    public func contextLanguage(for word: String, source: KeyboardLanguage) -> KeyboardLanguage? {
        guard word.count >= 3, Self.isWord(word, language: source),
              Self.isOrdinaryCase(word), !Self.marketingTerms.contains(word.lowercased()),
              let score = lexicon.score(of: word, language: source), score >= 350 else { return nil }
        return source
    }

    private func inferredSpelling(
        original: String, alternative: String, source: KeyboardLanguage,
        precedingLanguage: KeyboardLanguage?
    ) -> Decision? {
        guard lexicon.score(of: original, language: source) == nil else { return nil }
        if precedingLanguage == source, Self.isWord(original, language: source),
           let corrected = TypingCorrections.inferred(original, language: source, lexicon: lexicon) {
            return .correctSpelling(corrected)
        }
        if precedingLanguage == source.alternative,
           Self.isWord(alternative, language: source.alternative),
           let corrected = TypingCorrections.inferred(alternative, language: source.alternative, lexicon: lexicon) {
            return .correctAs(corrected)
        }
        return nil
    }

    private func evaluateShort(
        original: String, alternative: String, source: KeyboardLanguage,
        precedingLanguage: KeyboardLanguage?
    ) -> Decision {
        guard Self.isWord(original, language: source), Self.isOrdinaryCase(alternative) else {
            return .keep(.unsupportedWord)
        }
        let currentWords = source == .english ? Self.englishShortWords : Self.russianShortWords
        let targetWords = source == .english ? Self.russianShortWords : Self.englishShortWords
        guard targetWords.contains(alternative.lowercased()) else { return .keep(.shortWord) }
        guard !currentWords.contains(original.lowercased()) else { return .keep(.knownOriginal) }
        // Keep familiar two-letter labels such as AI or PC. For a single
        // ambiguous letter, defer unless the surrounding language supports it.
        if original.count == 2, let score = lexicon.score(of: original, language: source), score >= 350 {
            return .keep(.knownOriginal)
        }
        return precedingLanguage == source.alternative ? .correct : .deferShort
    }

    private static func preserveCase(of input: String, in word: String) -> String {
        if input == input.uppercased() { return word.uppercased() }
        if input == input.lowercased() { return word.lowercased() }
        return word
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
