import Foundation

/// Whole-word frequencies expressed in hundredths of the Zipf scale.
public struct WordLexicon: Sendable {
    private let english: [String: Int]
    private let russian: [String: Int]

    public init(english: [String: Int], russian: [String: Int]) {
        self.english = english
        self.russian = russian
    }

    public func score(of word: String, language: KeyboardLanguage) -> Int? {
        let normalized = word.lowercased()
        switch language {
        case .english: return english[normalized]
        case .russian: return russian[normalized]
        }
    }

    public func count(for language: KeyboardLanguage) -> Int {
        switch language {
        case .english: english.count
        case .russian: russian.count
        }
    }

    public enum LoadError: Error {
        case missingResource
        case invalidResource
    }

    public static func loadBundled() throws -> WordLexicon {
        try WordLexicon(english: load("en", expectedCount: 100_000), russian: load("ru", expectedCount: 150_000))
    }

    private static func load(_ language: String, expectedCount: Int) throws -> [String: Int] {
        guard let url = Bundle.module.url(forResource: "lexicon-" + language, withExtension: "deflate") else {
            throw LoadError.missingResource
        }
        let compressed = try Data(contentsOf: url) as NSData
        let decoded = try compressed.decompressed(using: .zlib) as Data
        guard let text = String(data: decoded, encoding: .utf8) else { throw LoadError.invalidResource }
        var words: [String: Int] = [:]
        words.reserveCapacity(expectedCount)
        for line in text.split(separator: "\n") {
            let columns = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard columns.count == 2, !columns[0].isEmpty,
                  let score = Int(columns[1]), (1...999).contains(score),
                  words.updateValue(score, forKey: String(columns[0])) == nil else {
                throw LoadError.invalidResource
            }
        }
        guard words.count == expectedCount else { throw LoadError.invalidResource }
        return words
    }
}
