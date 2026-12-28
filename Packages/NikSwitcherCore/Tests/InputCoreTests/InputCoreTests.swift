import XCTest
@testable import InputCore

final class InputCoreTests: XCTestCase {
    func testModifierChordTriggersOnlyAfterBothKeysReleased() {
        var chord = ModifierChordRecognizer(shortcut: .controlShift)
        XCTAssertFalse(chord.process(modifiers: .control))
        XCTAssertFalse(chord.process(modifiers: [.control, .shift]))
        XCTAssertFalse(chord.process(modifiers: .shift))
        XCTAssertTrue(chord.process(modifiers: []))
        XCTAssertFalse(chord.process(modifiers: []))
        XCTAssertFalse(chord.process(modifiers: .shift))
        XCTAssertFalse(chord.process(modifiers: [.control, .shift]))
        XCTAssertFalse(chord.process(modifiers: .control))
        XCTAssertTrue(chord.process(modifiers: []))
    }

    func testModifierChordDoesNotHijackOtherShortcuts() {
        var chord = ModifierChordRecognizer(shortcut: .controlShift)
        XCTAssertFalse(chord.process(modifiers: [.control, .shift]))
        XCTAssertFalse(chord.process(modifiers: [.control, .shift], otherInput: true))
        XCTAssertFalse(chord.process(modifiers: .control))
        XCTAssertFalse(chord.process(modifiers: []))
        XCTAssertFalse(chord.process(modifiers: [.control, .shift, .other]))
        XCTAssertFalse(chord.process(modifiers: [.control, .shift]))
        XCTAssertFalse(chord.process(modifiers: []))
        var option = ModifierChordRecognizer(shortcut: .optionShift)
        XCTAssertFalse(option.process(modifiers: [.option, .shift]))
        XCTAssertTrue(option.process(modifiers: []))
        var disabled = ModifierChordRecognizer(shortcut: .disabled)
        XCTAssertFalse(disabled.process(modifiers: [.control, .shift]))
        XCTAssertFalse(disabled.process(modifiers: []))
    }

    func testPhysicalKeysConvertThroughProvidedLayouts() {
        // Test fixtures for the physical keys used to type ghbdtn on U.S. QWERTY.
        let keys = [5, 4, 11, 2, 17, 45].map { PhysicalKey(code: UInt16($0)) }
        let russian: [UInt16: String] = [5: "п", 4: "р", 11: "и", 2: "в", 17: "е", 45: "т"]
        let english: [UInt16: String] = [5: "g", 4: "h", 11: "b", 2: "d", 17: "t", 45: "n"]
        XCTAssertEqual(LayoutConverter.convert(keys) { russian[$0.code] }, "привет")
        XCTAssertEqual(LayoutConverter.convert(keys) { english[$0.code] }, "ghbdtn")
    }

    func testConversionRejectsMissingTranslation() {
        XCTAssertNil(LayoutConverter.convert([PhysicalKey(code: 0)]) { _ in nil })
        XCTAssertNil(LayoutConverter.convert([]) { _ in "a" })
    }

    func testDoubleShiftOnlyMatchesOnSecondRelease() {
        var recognizer = DoubleShiftRecognizer()
        XCTAssertFalse(recognizer.process(.shiftDown, at: 0))
        XCTAssertFalse(recognizer.process(.shiftUp, at: 0.05))
        XCTAssertFalse(recognizer.process(.shiftDown, at: 0.14))
        XCTAssertTrue(recognizer.process(.shiftUp, at: 0.18))
        XCTAssertFalse(recognizer.process(.shiftUp, at: 0.19))
    }

    func testNormalShiftChordDoesNotTriggerGesture() {
        var recognizer = DoubleShiftRecognizer()
        recognizer.process(.shiftDown, at: 0)
        recognizer.process(.otherKey, at: 0.05)
        recognizer.process(.shiftUp, at: 0.10)
        recognizer.process(.shiftDown, at: 0.15)
        XCTAssertFalse(recognizer.process(.shiftUp, at: 0.20))
    }

    func testLateAndLongShiftTapsDoNotTriggerGesture() {
        var recognizer = DoubleShiftRecognizer()
        recognizer.process(.shiftDown, at: 0)
        recognizer.process(.shiftUp, at: 0.10)
        recognizer.process(.shiftDown, at: 0.50)
        XCTAssertFalse(recognizer.process(.shiftUp, at: 0.80))
        recognizer.process(.shiftDown, at: 0.90)
        XCTAssertFalse(recognizer.process(.shiftUp, at: 0.95))
    }
}

extension InputCoreTests {
    func testTypedTokenPreservesOneTrailingSpaceAndStartsNextWord() {
        var token = TypedToken()
        let key = PhysicalKey(code: 0)
        token.append(key, translated: "a", sourceID: "EN")
        token.append(key, translated: "b", sourceID: "EN")
        token.append(PhysicalKey(code: 49), translated: " ", sourceID: "EN")
        XCTAssertEqual(token.snapshot?.visibleText, "ab ")
        token.append(key, translated: "c", sourceID: "EN")
        XCTAssertEqual(token.snapshot?.visibleText, "c")
    }

    func testUncertainWordCannotBeReconstructedFromAFollowingSuffix() {
        var token = TypedToken()
        token.append(PhysicalKey(code: 0), translated: "a", sourceID: "EN")
        token.invalidate()
        token.append(PhysicalKey(code: 11), translated: "b", sourceID: "EN")
        XCTAssertNil(token.snapshot)
        XCTAssertFalse(token.isEmptyAtBoundary)
        token.append(PhysicalKey(code: 49), translated: " ", sourceID: "EN")
        XCTAssertTrue(token.isEmptyAtBoundary)
        token.append(PhysicalKey(code: 8), translated: "c", sourceID: "EN")
        XCTAssertEqual(token.snapshot?.text, "c")
    }

    func testBackspaceClearsOptionalSeparatorThenLetter() {
        var token = TypedToken()
        token.append(PhysicalKey(code: 0), translated: "a", sourceID: "EN")
        token.append(PhysicalKey(code: 11), translated: "b", sourceID: "EN")
        token.append(PhysicalKey(code: 49), translated: " ", sourceID: "EN")
        token.deleteLast()
        XCTAssertEqual(token.snapshot?.visibleText, "ab")
        token.deleteLast()
        XCTAssertEqual(token.snapshot?.text, "a")
        token.deleteLast()
        XCTAssertNil(token.snapshot)
    }
}

extension InputCoreTests {
    func testVisibleWordConversionPreservesCaseAndRejectsAmbiguousMappings() {
        let lower = PhysicalKey(code: 0)
        let upper = PhysicalKey(code: 0, modifiers: .shift)
        let duplicate = PhysicalKey(code: 1)
        let source: (PhysicalKey) -> String? = { key in key == upper ? "A" : "a" }
        let destination: (PhysicalKey) -> String? = { key in
            if key == upper { return "Ф" }
            return key == duplicate ? "ы" : "ф"
        }
        XCTAssertEqual(
            LayoutConverter.convertVisibleWord("Aa", candidates: [lower, upper], source: source, destination: destination),
            "Фф"
        )
        XCTAssertNil(LayoutConverter.convertVisibleWord("a", candidates: [lower, duplicate], source: source, destination: destination))
        XCTAssertNil(LayoutConverter.convertVisibleWord("a1", candidates: [lower], source: source, destination: destination))
        XCTAssertNil(LayoutConverter.convertVisibleWord("b", candidates: [lower], source: source, destination: destination))
        XCTAssertNil(LayoutConverter.convertVisibleWord("a", candidates: [lower], source: source, destination: source))
    }
}

extension InputCoreTests {
    func testBundledLexiconsAndBilingualDetection() throws {
        let lexicon = try WordLexicon.loadBundled()
        XCTAssertEqual(lexicon.count(for: .english), 100_000)
        XCTAssertEqual(lexicon.count(for: .russian), 150_000)
        let detector = LanguageDetector(lexicon: lexicon)
        XCTAssertEqual(detector.evaluate(original: "ghbdtn", alternative: "привет", source: .english), .correct)
        XCTAssertEqual(detector.evaluate(original: "руддщ", alternative: "hello", source: .russian), .correct)
        XCTAssertEqual(detector.evaluate(original: "цщкдв", alternative: "world", source: .russian), .correct)
        XCTAssertEqual(detector.evaluate(original: "hf,jnftn", alternative: "работает", source: .english), .correct)
        XCTAssertEqual(detector.evaluate(original: "Ghbdtn", alternative: "Привет", source: .english), .correct)
        XCTAssertEqual(detector.evaluate(original: "hello", alternative: "руддщ", source: .english), .keep(.knownOriginal))
        XCTAssertEqual(detector.evaluate(original: "привет", alternative: "ghbdtn", source: .russian), .keep(.knownOriginal))
        XCTAssertEqual(detector.evaluate(original: "gh", alternative: "пр", source: .english), .keep(.shortWord))
        XCTAssertEqual(detector.evaluate(original: "GHBDTN", alternative: "ПРИВЕТ", source: .english), .keep(.unsupportedWord))
        XCTAssertEqual(detector.evaluate(original: "ghbdtn1", alternative: "привет1", source: .english), .keep(.unsupportedWord))
        XCTAssertEqual(detector.evaluate(original: "hello,", alternative: "руддщб", source: .english), .keep(.knownOriginal))
        XCTAssertEqual(detector.evaluate(original: "it.", alternative: "шею", source: .english), .keep(.knownOriginal))
    }

    func testDetectorKeepsAmbiguousAndUnknownWords() {
        let lexicon = WordLexicon(english: ["test": 490], russian: ["еуые": 500, "мир": 510, "редкий": 200])
        let detector = LanguageDetector(lexicon: lexicon)
        XCTAssertEqual(detector.evaluate(original: "test", alternative: "еуые", source: .english), .keep(.knownOriginal))
        XCTAssertEqual(detector.evaluate(original: "zzzzz", alternative: "яяяяя", source: .english), .keep(.unknownAlternative))
        XCTAssertEqual(detector.evaluate(original: "htlrbq", alternative: "редкий", source: .english), .keep(.lowConfidence))
        XCTAssertEqual(detector.evaluate(original: "vbh", alternative: "мир", source: .english), .correct)
    }

    func testVisibleLayoutPunctuationCanBeReconstructed() {
        let keys = [PhysicalKey(code: 0), PhysicalKey(code: 1)]
        let original: (PhysicalKey) -> String? = { $0.code == 0 ? "," : "h" }
        let target: (PhysicalKey) -> String? = { $0.code == 0 ? "б" : "р" }
        XCTAssertEqual(
            LayoutConverter.convertVisibleWord("h,", candidates: keys, source: original, destination: target),
            "рб"
        )
        XCTAssertNil(LayoutConverter.convertVisibleWord("h/", candidates: keys, source: original, destination: target))
    }

    func testContextualShortWordsAndMarketingVocabulary() throws {
        let detector = LanguageDetector(lexicon: try WordLexicon.loadBundled())

        XCTAssertEqual(detector.evaluate(original: "b", alternative: "и", source: .english,
                                         precedingLanguage: .russian), .correct)
        XCTAssertEqual(detector.evaluate(original: "b", alternative: "и", source: .english,
                                         precedingLanguage: .english), .deferShort)
        XCTAssertEqual(detector.evaluate(original: "z", alternative: "я", source: .english), .deferShort)
        XCTAssertEqual(detector.evaluate(original: "a", alternative: "ф", source: .english,
                                         precedingLanguage: .russian), .keep(.shortWord))
        XCTAssertEqual(detector.evaluate(original: "и", alternative: "b", source: .russian,
                                         precedingLanguage: .english), .keep(.shortWord))
        XCTAssertEqual(detector.evaluate(original: "ф", alternative: "a", source: .russian,
                                         precedingLanguage: .english), .correct)
        XCTAssertEqual(detector.evaluate(original: "yt", alternative: "не", source: .english,
                                         precedingLanguage: .russian), .correct)

        XCTAssertEqual(detector.contextLanguage(for: "работает", source: .russian), .russian)
        XCTAssertNil(detector.contextLanguage(for: "LinkedIn", source: .english))
        XCTAssertNil(detector.contextLanguage(for: "Ads", source: .english))
        XCTAssertEqual(detector.evaluate(original: "СЕК", alternative: "CTR", source: .russian), .correct)
        XCTAssertEqual(detector.evaluate(original: "КЩШ", alternative: "ROI", source: .russian), .correct)
        XCTAssertEqual(detector.evaluate(original: "ДЕМ", alternative: "LTV", source: .russian), .correct)
        XCTAssertEqual(detector.evaluate(original: "сек", alternative: "ctr", source: .russian), .keep(.knownOriginal))
        XCTAssertEqual(detector.evaluate(original: "Пщщпду", alternative: "Google", source: .russian), .correct)
        XCTAssertEqual(detector.evaluate(original: "Пщщпдду", alternative: "Googlle", source: .russian), .correctAs("Google"))
        XCTAssertEqual(detector.evaluate(original: "ДштлувШт", alternative: "LinkedIn", source: .russian), .correct)
        XCTAssertEqual(detector.evaluate(original: "Фвы", alternative: "Ads", source: .russian), .correct)
        XCTAssertEqual(detector.evaluate(original: "Lfkmit", alternative: "Дальше", source: .english), .correct)
    }

    func testCommonTypingErrorsWithAndWithoutLayoutChange() throws {
        let detector = LanguageDetector(lexicon: try WordLexicon.loadBundled())
        XCTAssertEqual(detector.evaluate(original: "тшсу", alternative: "nice", source: .russian), .correct)
        XCTAssertEqual(detector.evaluate(original: "тсшу", alternative: "ncie", source: .russian), .correctAs("nice"))
        XCTAssertEqual(detector.evaluate(original: "teh", alternative: "еру", source: .english), .correctSpelling("the"))
        XCTAssertEqual(detector.evaluate(original: "recieve", alternative: "кусшуму", source: .english), .correctSpelling("receive"))
        XCTAssertEqual(detector.evaluate(original: "првиет", alternative: "ghdbtn", source: .russian), .correctSpelling("привет"))
        XCTAssertEqual(detector.evaluate(original: "тамок", alternative: "nfvjr", source: .russian), .correctSpelling("таком"))
        XCTAssertEqual(detector.evaluate(original: "helllo", alternative: "рудддщ", source: .english,
                                         precedingLanguage: .english), .correctSpelling("hello"))
        XCTAssertEqual(detector.evaluate(original: "рудддщ", alternative: "helllo", source: .russian,
                                         precedingLanguage: .english), .correctAs("hello"))
        XCTAssertEqual(detector.evaluate(original: "form", alternative: "ащкь", source: .english,
                                         precedingLanguage: .english), .keep(.knownOriginal))
        XCTAssertFalse(LanguageDetector.Decision.correctSpelling("the").switchesLayout)
    }

    func testPhysicalPunctuationCanBelongToRussianCandidate() {
        var token = TypedToken()
        for character in "hf,jnftn" {
            token.append(PhysicalKey(code: 0), translated: String(character), sourceID: "EN",
                         allowLayoutPunctuation: true)
        }
        token.append(PhysicalKey(code: 49), translated: " ", sourceID: "EN")
        XCTAssertEqual(token.snapshot?.visibleText, "hf,jnftn ")
        token.append(PhysicalKey(code: 0), translated: "a", sourceID: "EN")
        XCTAssertEqual(token.snapshot?.visibleText, "a")
    }
}
