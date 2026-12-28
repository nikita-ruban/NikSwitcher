import Foundation
import InputCore

private let englishKeys = Array("qwertyuiop[]asdfghjkl;'zxcvbnm,.`")
private let russianKeys = Array("йцукенгшщзхъфывапролджэячсмитьбюё")
private let shiftedEnglish = Array("QWERTYUIOP{}ASDFGHJKL:\"ZXCVBNM<>~")
private let shiftedRussian = Array("ЙЦУКЕНГШЩЗХЪФЫВАПРОЛДЖЭЯЧСМИТЬБЮЁ")
private let enToRu = Dictionary(uniqueKeysWithValues:
    Array(zip(englishKeys, russianKeys)) + Array(zip(shiftedEnglish, shiftedRussian)))
private let ruToEn = Dictionary(uniqueKeysWithValues:
    Array(zip(russianKeys, englishKeys)) + Array(zip(shiftedRussian, shiftedEnglish)))

private func convert(_ text: String, from language: KeyboardLanguage) -> String? {
    let table = language == .english ? enToRu : ruToEn
    let result = text.compactMap { table[$0] }
    return result.count == text.count ? String(result) : nil
}

private func validWord(_ text: String, language: KeyboardLanguage) -> Bool {
    guard (3...64).contains(text.count) else { return false }
    let alphabet = language == .english ? "abcdefghijklmnopqrstuvwxyz" : "абвгдеёжзийклмнопрстуфхцчшщъыьэюя"
    guard text.lowercased().allSatisfy({ alphabet.contains($0) }) else { return false }
    return text == text.lowercased() || (text.first?.isUppercase == true && text.dropFirst() == text.dropFirst().lowercased())
}

private struct Metrics {
    var correctTokens = 0
    var falsePositives = 0
    var spellingEdits = 0
    var simulatedErrors = 0
    var fixedErrors = 0
    var decisionTimes: [UInt64] = []

    var p95Milliseconds: Double {
        let sorted = decisionTimes.sorted()
        guard !sorted.isEmpty else { return 0 }
        return Double(sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.95))]) / 1_000_000
    }

    mutating func decision(
        _ detector: LanguageDetector, original: String, alternative: String, source: KeyboardLanguage
    ) -> LanguageDetector.Decision {
        let start = DispatchTime.now().uptimeNanoseconds
        let result = detector.evaluate(original: original, alternative: alternative, source: source)
        decisionTimes.append(DispatchTime.now().uptimeNanoseconds - start)
        return result
    }

    var recall: Double {
        simulatedErrors == 0 ? 0 : Double(fixedErrors) / Double(simulatedErrors)
    }

    var falsePositiveRate: Double {
        correctTokens == 0 ? 0 : Double(falsePositives) / Double(correctTokens)
    }
}

private func evaluate(
    file: URL, language: KeyboardLanguage, detector: LanguageDetector
) throws -> Metrics {
    var metrics = Metrics()
    let content = try String(contentsOf: file, encoding: .utf8)
    for line in content.split(separator: "\n") where line.hasPrefix("# text = ") {
        for surface in line.dropFirst(9).split(whereSeparator: \.isWhitespace) {
            let word = String(surface)
            metrics.correctTokens += 1
            if let alternative = convert(word, from: language) {
                let decision = metrics.decision(detector, original: word, alternative: alternative, source: language)
                if decision.switchesLayout { metrics.falsePositives += 1 }
                if case .correctSpelling = decision { metrics.spellingEdits += 1 }
            }

            // Whole words with an unambiguous ANSI/Russian-PC key mapping.
            guard validWord(word, language: language), let incorrect = convert(word, from: language) else { continue }
            metrics.simulatedErrors += 1
            let decision = metrics.decision(detector, original: incorrect, alternative: word, source: language.alternative)
            if decision.switchesLayout, decision.replacement(for: word) == word {
                metrics.fixedErrors += 1
            }
        }
    }
    return metrics
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 2 else {
    print("Usage: LexiconBenchmark CORPUS_DIRECTORY dev|test [shortScore longScore punctuationScore]")
    exit(2)
}
let directory = URL(fileURLWithPath: arguments[0])
let split = arguments[1]
guard ["dev", "test"].contains(split) else { exit(2) }
let thresholds: LanguageDetector.Thresholds
if arguments.count == 5,
   let short = Int(arguments[2]), let long = Int(arguments[3]), let punctuation = Int(arguments[4]) {
    thresholds = .init(shortWordScore: short, longWordScore: long, punctuationScore: punctuation)
} else {
    thresholds = .init()
}
let lexicon = try WordLexicon.loadBundled()
let detector = LanguageDetector(lexicon: lexicon, thresholds: thresholds)

private var evaluated: [KeyboardLanguage: Metrics] = [:]
for language in KeyboardLanguage.allCases {
    let code = language.rawValue.lowercased()
    let metrics = try evaluate(file: directory.appendingPathComponent("\(code)-\(split).conllu"), language: language, detector: detector)
    evaluated[language] = metrics
    print(String(format: "%@ correct=%d false=%d false_rate=%.3f%% spelling=%d errors=%d fixed=%d recall=%.2f%% p95=%.3fms",
                 language.rawValue, metrics.correctTokens, metrics.falsePositives, metrics.falsePositiveRate * 100,
                 metrics.spellingEdits, metrics.simulatedErrors, metrics.fixedErrors, metrics.recall * 100, metrics.p95Milliseconds))
}
for source in KeyboardLanguage.allCases {
    guard let kept = evaluated[source], let corrected = evaluated[source.alternative] else { continue }
    let count = kept.falsePositives + corrected.fixedErrors
    let precision = count == 0 ? 0 : Double(corrected.fixedErrors) / Double(count)
    print(String(format: "%@→%@ precision=%.2f%% recall=%.2f%%",
                 source.rawValue, source.alternative.rawValue, precision * 100, corrected.recall * 100))
}
