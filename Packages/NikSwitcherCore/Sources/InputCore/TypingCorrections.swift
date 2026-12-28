import Foundation

/// Deliberately small, auditable spelling rules. Exact common errors may
/// occur in a corpus dictionary, so they are considered separately from
/// ordinary lexical membership.
enum TypingCorrections {
    private static let english: [String: String] = [
        "teh": "the", "hte": "the", "adn": "and", "taht": "that",
        "thier": "their", "recieve": "receive", "recieved": "received",
        "adress": "address", "addres": "address", "definately": "definitely",
        "seperate": "separate", "occured": "occurred", "tommorow": "tomorrow",
        "becuase": "because", "becasue": "because", "wierd": "weird",
        "freind": "friend", "exmaple": "example", "helol": "hello",
        "wrold": "world", "ncie": "nice", "gooogle": "google",
        "googlle": "google", "linkdein": "linkedin", "liknedin": "linkedin"
    ]

    private static let russian: [String: String] = [
        "првиет": "привет", "привте": "привет", "спсибо": "спасибо",
        "спасбио": "спасибо", "пожалуста": "пожалуйста", "пажалуйста": "пожалуйста",
        "чтото": "что-то", "когдато": "когда-то", "ктонибудь": "кто-нибудь",
        "какойто": "какой-то", "вобщем": "в общем", "вотбщем": "в общем",
        "тамок": "таком", "распостраненные": "распространенные",
        "распостранённые": "распространённые", "распостранеённые": "распространённые"
    ]

    static func explicit(_ word: String, language: KeyboardLanguage) -> String? {
        let map = language == .english ? english : russian
        guard let corrected = map[word.lowercased()] else { return nil }
        return preserveCase(of: word, in: corrected)
    }

    /// Only infer adjacent transpositions and repeated letters, never an
    /// unrestricted edit-distance search. Require one high-frequency result
    /// with a tenfold frequency lead over the next candidate.
    static func inferred(_ word: String, language: KeyboardLanguage, lexicon: WordLexicon) -> String? {
        guard (4...24).contains(word.count), word == word.lowercased(),
              word.allSatisfy(\.isLetter), lexicon.score(of: word, language: language) == nil else { return nil }
        let letters = Array(word)
        var variants = Set<String>()
        for index in 0..<(letters.count - 1) {
            var edited = letters
            if letters[index] == letters[index + 1] {
                edited.remove(at: index)
            } else {
                edited.swapAt(index, index + 1)
            }
            variants.insert(String(edited))
        }
        let ranked = variants.compactMap { candidate -> (word: String, score: Int)? in
            guard let score = lexicon.score(of: candidate, language: language), score >= 420 else { return nil }
            return (candidate, score)
        }.sorted { $0.score > $1.score }
        guard let best = ranked.first else { return nil }
        if ranked.count > 1, best.score - ranked[1].score < 100 { return nil }
        return best.word
    }

    private static func preserveCase(of input: String, in word: String) -> String {
        if input == input.uppercased() { return word.uppercased() }
        if input == input.lowercased() { return word }
        if input.first?.isUppercase == true { return word.prefix(1).uppercased() + word.dropFirst() }
        return word
    }
}
