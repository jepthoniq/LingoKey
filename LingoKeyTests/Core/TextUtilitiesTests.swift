import Foundation
import XCTest
#if canImport(LingoKey)
@testable import LingoKey
#else
@testable import LingoKeyCore
#endif

final class TextUtilitiesTests: XCTestCase {
    // MARK: Direction

    func testDominantDirectionForArabicEnglishAndMixed() {
        XCTAssertEqual(TextUtilities.dominantDirection(of: "Hello, how are you?"), .ltr)
        XCTAssertEqual(TextUtilities.dominantDirection(of: "مرحبا كيف حالك؟"), .rtl)
        XCTAssertEqual(TextUtilities.dominantDirection(of: "Hello مرحبا بالعالم"), .rtl)
        XCTAssertEqual(TextUtilities.dominantDirection(of: "مرحبا hello world"), .ltr)
        XCTAssertEqual(TextUtilities.dominantDirection(of: "12345 !!!"), .ltr)
        XCTAssertTrue(TextUtilities.containsArabicScript("Hello مرحبا"))
        XCTAssertFalse(TextUtilities.containsArabicScript("Hello world"))
    }

    // MARK: Normalization

    func testNormalizedLookupStripsCaseWhitespacePunctuationAndArabicDiacritics() {
        XCTAssertEqual(TextUtilities.normalizedForLookup("  Hello,   WORLD!  "), "hello, world")
        XCTAssertEqual(TextUtilities.normalizedForLookup("مرحباً"), TextUtilities.normalizedForLookup("مرحبا"))
        XCTAssertEqual(TextUtilities.normalizedForLookup("مــرحبا"), "مرحبا")
        XCTAssertEqual(TextUtilities.normalizedForLookup("How are you?"), "how are you")
    }

    func testSuffixRespectsCharacterCount() {
        XCTAssertEqual(TextUtilities.suffix("abcdef", maxLength: 3), "def")
        XCTAssertEqual(TextUtilities.suffix("abc", maxLength: 10), "abc")
        XCTAssertEqual(TextUtilities.suffix("abc", maxLength: 0), "")
        XCTAssertEqual(TextUtilities.suffix("مرحبا بالعالم", maxLength: 5), "لعالم")
    }

    // MARK: Keyboard extraction

    func testKeyboardContextExtraction() {
        XCTAssertNil(KeyboardTextExtractor.extractSource(beforeContext: nil))
        XCTAssertNil(KeyboardTextExtractor.extractSource(beforeContext: "   \n"))
        XCTAssertNil(KeyboardTextExtractor.extractSource(beforeContext: "123 !!! ؟؟"))
        XCTAssertEqual(KeyboardTextExtractor.extractSource(beforeContext: "Hello there  "), "Hello there")
        XCTAssertEqual(KeyboardTextExtractor.extractSource(beforeContext: "  مرحبا  "), "مرحبا")

        let long = String(repeating: "a", count: 900) + " end"
        let extracted = KeyboardTextExtractor.extractSource(beforeContext: long, maxLength: 20)
        XCTAssertEqual(extracted?.count, 20)
        XCTAssertEqual(extracted, TextUtilities.suffix(long.trimmingCharacters(in: .whitespacesAndNewlines), maxLength: 20))
    }

    func testReplaceLimitIsEnforced() {
        XCTAssertTrue(KeyboardTextExtractor.canReplaceSource(String(repeating: "a", count: 120)))
        XCTAssertFalse(KeyboardTextExtractor.canReplaceSource(String(repeating: "a", count: 121)))

        XCTAssertEqual(KeyboardTextExtractor.replacementDeleteCount(beforeContext: "Hello", source: "Hello"), 5)
        XCTAssertEqual(KeyboardTextExtractor.replacementDeleteCount(beforeContext: "Hello  ", source: "Hello"), 7)
        XCTAssertEqual(KeyboardTextExtractor.replacementDeleteCount(beforeContext: "  Hello", source: "Hello"), 5)
        XCTAssertEqual(KeyboardTextExtractor.replacementDeleteCount(beforeContext: "مرحبا ", source: "مرحبا"), 6)
        XCTAssertNil(KeyboardTextExtractor.replacementDeleteCount(beforeContext: "Hello", source: "World"))
        XCTAssertNil(KeyboardTextExtractor.replacementDeleteCount(beforeContext: nil, source: "Hello"))
        XCTAssertNil(KeyboardTextExtractor.replacementDeleteCount(beforeContext: "Hello", source: ""))
    }

    func testAutoCapitalization() {
        XCTAssertTrue(KeyboardTextExtractor.shouldAutoCapitalize(context: nil))
        XCTAssertTrue(KeyboardTextExtractor.shouldAutoCapitalize(context: ""))
        XCTAssertTrue(KeyboardTextExtractor.shouldAutoCapitalize(context: "Hello."))
        XCTAssertTrue(KeyboardTextExtractor.shouldAutoCapitalize(context: "Hello! "))
        XCTAssertTrue(KeyboardTextExtractor.shouldAutoCapitalize(context: "Line\n"))
        XCTAssertTrue(KeyboardTextExtractor.shouldAutoCapitalize(context: "Hello?   "))
        XCTAssertFalse(KeyboardTextExtractor.shouldAutoCapitalize(context: "Hello"))
        XCTAssertFalse(KeyboardTextExtractor.shouldAutoCapitalize(context: "Hello, "))
    }

    // MARK: Clipboard policy

    private let policy = ClipboardSuggestionPolicy()

    func testClipboardPolicySuggestsForeignText() {
        let decision = policy.evaluate(
            text: "Hello, how are you?",
            targetLanguageID: "ar",
            detectedLanguageID: "en",
            isPairSupported: true,
            fingerprint: "fp1",
            lastHandledFingerprint: nil
        )
        XCTAssertEqual(decision, .suggest(detectedLanguageID: "en"))
    }

    func testClipboardPolicyArabicToEnglish() {
        let decision = policy.evaluate(
            text: "وين المطار؟",
            targetLanguageID: "en",
            detectedLanguageID: "ar",
            isPairSupported: true,
            fingerprint: "fp2",
            lastHandledFingerprint: nil
        )
        XCTAssertEqual(decision, .suggest(detectedLanguageID: "ar"))
    }

    func testClipboardPolicySuppressesDuplicatesAndSameTarget() {
        XCTAssertEqual(
            policy.evaluate(text: "Hello", targetLanguageID: "ar", detectedLanguageID: "en", isPairSupported: true, fingerprint: "fp", lastHandledFingerprint: "fp"),
            .ignore(.duplicate)
        )
        XCTAssertEqual(
            policy.evaluate(text: "Hello", targetLanguageID: "en", detectedLanguageID: "en", isPairSupported: true, fingerprint: "fp", lastHandledFingerprint: nil),
            .ignore(.sameAsTarget)
        )
        XCTAssertEqual(
            policy.evaluate(text: "different", targetLanguageID: "ar", detectedLanguageID: "en", isPairSupported: true, fingerprint: "fp-new", lastHandledFingerprint: "fp"),
            .suggest(detectedLanguageID: "en")
        )
    }

    func testClipboardPolicyRejectsImplausibleText() {
        XCTAssertEqual(policy.evaluate(text: "   ", targetLanguageID: "ar", detectedLanguageID: "en", isPairSupported: true, fingerprint: "a", lastHandledFingerprint: nil), .ignore(.empty))
        XCTAssertEqual(policy.evaluate(text: "a", targetLanguageID: "ar", detectedLanguageID: "en", isPairSupported: true, fingerprint: "a", lastHandledFingerprint: nil), .ignore(.tooShort))
        XCTAssertEqual(policy.evaluate(text: String(repeating: "a", count: 401), targetLanguageID: "ar", detectedLanguageID: "en", isPairSupported: true, fingerprint: "a", lastHandledFingerprint: nil), .ignore(.tooLong))
        XCTAssertEqual(policy.evaluate(text: "12345", targetLanguageID: "ar", detectedLanguageID: "en", isPairSupported: true, fingerprint: "a", lastHandledFingerprint: nil), .ignore(.noLetters))
        XCTAssertEqual(policy.evaluate(text: "https://example.com", targetLanguageID: "ar", detectedLanguageID: "en", isPairSupported: true, fingerprint: "a", lastHandledFingerprint: nil), .ignore(.looksLikeURL))
        XCTAssertEqual(policy.evaluate(text: "www.example.com/page", targetLanguageID: "ar", detectedLanguageID: "en", isPairSupported: true, fingerprint: "a", lastHandledFingerprint: nil), .ignore(.looksLikeURL))
        XCTAssertEqual(policy.evaluate(text: "someone@example.com", targetLanguageID: "ar", detectedLanguageID: "en", isPairSupported: true, fingerprint: "a", lastHandledFingerprint: nil), .ignore(.looksLikeURL))
        XCTAssertEqual(policy.evaluate(text: "Bonjour", targetLanguageID: "ar", detectedLanguageID: nil, isPairSupported: true, fingerprint: "a", lastHandledFingerprint: nil), .ignore(.detectionUncertain))
        XCTAssertEqual(policy.evaluate(text: "Bonjour", targetLanguageID: "ar", detectedLanguageID: "fr", isPairSupported: false, fingerprint: "a", lastHandledFingerprint: nil), .ignore(.pairUnsupported))
    }

    func testFingerprintIsDeterministicAndDoesNotContainText() {
        let first = LocalFingerprint.fingerprint("secret clipboard text")
        let second = LocalFingerprint.fingerprint("secret clipboard text")
        let other = LocalFingerprint.fingerprint("different text")
        XCTAssertEqual(first, second)
        XCTAssertNotEqual(first, other)
        XCTAssertFalse(first.contains("secret"))
        XCTAssertFalse(first.contains("clipboard"))
        XCTAssertFalse(LocalFingerprint.fingerprint("Secret clipboard text").isEmpty)
    }

    // MARK: Shift state machine

    func testShiftOneShotConsumesAfterLetter() {
        var machine = ShiftStateMachine()
        XCTAssertEqual(machine.state, .off)
        XCTAssertFalse(machine.isUppercase)
        machine.tapShift(at: 10.0)
        XCTAssertEqual(machine.state, .oneShot)
        XCTAssertTrue(machine.isUppercase)
        machine.consumeLetter()
        XCTAssertEqual(machine.state, .off)
        XCTAssertFalse(machine.isUppercase)
    }

    func testShiftDoubleTapLocksCapsUntilTappedAgain() {
        var machine = ShiftStateMachine(doubleTapInterval: 0.4)
        machine.tapShift(at: 1.00)
        machine.tapShift(at: 1.20)
        XCTAssertEqual(machine.state, .locked)
        machine.consumeLetter()
        machine.consumeLetter()
        XCTAssertEqual(machine.state, .locked)
        machine.tapShift(at: 5.0)
        XCTAssertEqual(machine.state, .off)
    }

    func testShiftTapsOutsideIntervalDoNotLock() {
        var machine = ShiftStateMachine(doubleTapInterval: 0.4)
        machine.tapShift(at: 1.00)
        machine.tapShift(at: 1.60)
        XCTAssertEqual(machine.state, .off)
        machine.tapShift(at: 2.00)
        XCTAssertEqual(machine.state, .oneShot)
        machine.reset()
        XCTAssertEqual(machine.state, .off)
    }

    // MARK: Layout data

    func testEnglishLetterLayoutHasFullAlphabetAndRequiredKeys() {
        let layout = KeyboardLayoutProvider.layout(language: .english, page: .letters, needsGlobe: true)
        XCTAssertFalse(layout.contentIsRTL)
        XCTAssertEqual(layout.rows.count, 4)
        let characters = layout.characterKeys
        XCTAssertEqual(characters.count, 26)
        XCTAssertEqual(Set(characters).count, 26)
        XCTAssertEqual(Set(characters), Set("abcdefghijklmnopqrstuvwxyz".map(String.init)))
        XCTAssertTrue(layout.rows[2].keys.contains { $0.kind == .shift })
        XCTAssertTrue(layout.rows[2].keys.contains { $0.kind == .backspace })
        let bottomKinds = layout.rows[3].keys.map(\.kind)
        XCTAssertEqual(bottomKinds, [.globe, .modeSwitch, .translationBubble, .space, .layoutSwitch, .returnKey])
        XCTAssertEqual(layout.rows[3].keys.first { $0.kind == .layoutSwitch }?.label, "ع")
        XCTAssertEqual(layout.rows[3].keys.first { $0.kind == .modeSwitch }?.label, "123")

        XCTAssertEqual(KeyAlternates.alternates(for: "a", language: .english).first, "a")
        XCTAssertTrue(KeyAlternates.alternates(for: "a", language: .english).contains("à"))
        XCTAssertEqual(KeyAlternates.alternates(for: "q", language: .english), [])
        XCTAssertEqual(KeyAlternates.alternates(for: "ا", language: .arabic), ["ا", "أ", "إ", "آ", "ٱ"])
        XCTAssertTrue(KeyAlternates.alternates(for: "و", language: .arabic).contains("ؤ"))
        XCTAssertTrue(KeyAlternates.alternates(for: "ه", language: .arabic).isEmpty)
        XCTAssertTrue(KeyAlternates.alternates(for: "ة", language: .arabic).isEmpty)
        XCTAssertEqual(TranslationLanguage.language(for: "en")?.flagAssetName, "flag_GB")
        XCTAssertEqual(TranslationLanguage.language(for: "ar")?.flagAssetName, "flag_IQ")
    }

    func testArabicLetterLayoutContainsExpectedLetters() {
        let layout = KeyboardLayoutProvider.layout(language: .arabic, page: .letters, needsGlobe: true)
        XCTAssertFalse(layout.contentIsRTL)
        XCTAssertEqual(layout.rows.count, 4)
        XCTAssertEqual(layout.rows[0].keys.count, 11)
        XCTAssertEqual(layout.rows[0].keys.first?.label, "ض")
        XCTAssertEqual(layout.rows[1].keys.count, 11)
        XCTAssertEqual(layout.rows[2].keys.count, 10)
        XCTAssertTrue(layout.rows[2].keys.first?.kind.isCharacter == true)
        XCTAssertEqual(layout.rows[2].keys.last?.kind, .backspace)
        let characters = layout.characterKeys
        for expected in ["ض", "ص", "ي", "ب", "ا", "ت", "ش", "و", "ز", "ظ", "ء", "ى"] {
            XCTAssertTrue(characters.contains(expected), "Missing Arabic key \(expected)")
        }
        for row in layout.rows {
            let labels = row.keys.compactMap { key -> String? in
                if case .character(let value) = key.kind { return value }
                return nil
            }
            XCTAssertEqual(Set(labels).count, labels.count, "A row should not repeat keys")
        }
        XCTAssertEqual(layout.rows[3].keys.first { $0.kind == .layoutSwitch }?.label, "EN")
        XCTAssertEqual(layout.rows[3].keys.first { $0.kind == .modeSwitch }?.label, "١٢٣")
        XCTAssertTrue(layout.rows[3].keys.contains { $0.kind == .diacritics })
        XCTAssertFalse(layout.rows[3].keys.contains { $0.kind == .shift })
    }

    func testNumbersAndSymbolsPages() {
        let englishNumbers = KeyboardLayoutProvider.layout(language: .english, page: .numbers)
        XCTAssertTrue(englishNumbers.characterKeys.contains("1"))
        XCTAssertTrue(englishNumbers.characterKeys.contains("0"))
        XCTAssertEqual(englishNumbers.rows[3].keys.first { $0.kind == .modeSwitch }?.label, "#+=")

        let englishSymbols = KeyboardLayoutProvider.layout(language: .english, page: .symbols)
        XCTAssertTrue(englishSymbols.characterKeys.contains("€"))
        XCTAssertEqual(englishSymbols.rows[3].keys.first { $0.kind == .modeSwitch }?.label, "ABC")

        let arabicNumbers = KeyboardLayoutProvider.layout(language: .arabic, page: .numbers)
        XCTAssertFalse(arabicNumbers.contentIsRTL)
        XCTAssertEqual(arabicNumbers.rows[0].keys.map(\.label), ["١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩", "٠"])
        XCTAssertEqual(arabicNumbers.rows[3].keys.first { $0.kind == .modeSwitch }?.label, "#+=")

        let arabicSymbols = KeyboardLayoutProvider.layout(language: .arabic, page: .symbols)
        XCTAssertEqual(arabicSymbols.rows[3].keys.first { $0.kind == .modeSwitch }?.label, "ABC")
        // Each mode-key label names the page it navigates to.
        XCTAssertEqual(KeyboardLayoutProvider.modeKeyLabel(language: .english, page: .numbers), "#+=")
        XCTAssertEqual(KeyboardLayoutProvider.modeKeyLabel(language: .arabic, page: .arabicDiacritics), "١٢٣")

        XCTAssertEqual(KeyboardLayoutProvider.nextPage(after: .letters, language: .english), .numbers)
        XCTAssertEqual(KeyboardLayoutProvider.nextPage(after: .numbers, language: .english), .symbols)
        XCTAssertEqual(KeyboardLayoutProvider.nextPage(after: .symbols, language: .english), .letters)
        XCTAssertEqual(KeyboardLayoutProvider.nextPage(after: .arabicDiacritics, language: .arabic), .numbers)
    }

    func testEnglishShiftedLayoutUppercasesLabelsOnly() {
        let lower = KeyboardLayoutProvider.layout(language: .english, page: .letters, shifted: false)
        let upper = KeyboardLayoutProvider.layout(language: .english, page: .letters, shifted: true)
        XCTAssertEqual(lower.rows[0].keys.prefix(3).map(\.label), ["q", "w", "e"])
        XCTAssertEqual(upper.rows[0].keys.prefix(3).map(\.label), ["Q", "W", "E"])
        XCTAssertEqual(lower.rows[0].keys.first?.kind, upper.rows[0].keys.first?.kind)
        XCTAssertTrue(upper.rows[0].keys.allSatisfy { key in
            if case .character = key.kind { return key.label == key.label.uppercased() }
            return true
        })
        // The shift state never rewrites Arabic layouts.
        let arabic = KeyboardLayoutProvider.layout(language: .arabic, page: .letters, shifted: true)
        XCTAssertEqual(arabic.rows[0].keys.first?.label, "ض")
    }

    func testArabicDiacriticsPageAndGlobeOptional() {
        let diacritics = KeyboardLayoutProvider.layout(language: .arabic, page: .arabicDiacritics, needsGlobe: true)
        XCTAssertFalse(diacritics.contentIsRTL)
        XCTAssertTrue(diacritics.characterKeys.contains("َ"))
        XCTAssertTrue(diacritics.characterKeys.contains("أ"))
        XCTAssertTrue(diacritics.characterKeys.contains("ـ"))
        XCTAssertTrue(diacritics.rows[3].keys.contains { $0.kind == .diacritics })

        let withoutGlobe = KeyboardLayoutProvider.layout(language: .english, page: .letters, needsGlobe: false)
        XCTAssertFalse(withoutGlobe.rows[3].keys.contains { $0.kind == .globe })
        XCTAssertTrue(withoutGlobe.rows[3].keys.contains { $0.kind == .layoutSwitch })
        XCTAssertTrue(withoutGlobe.rows[3].keys.contains { $0.kind == .space })
        XCTAssertTrue(withoutGlobe.rows[3].keys.contains { $0.kind == .returnKey })
    }

    // MARK: Heuristic detector (fallback)

    func testHeuristicDetectorIsApproximate() async {
        let detector = HeuristicLanguageDetector()
        let arabic = await detector.detect("مرحبا كيف حالك؟")
        XCTAssertEqual(arabic?.languageID, "ar")
        XCTAssertEqual(arabic?.isApproximate, true)
        let english = await detector.detect("Hello, how are you?")
        XCTAssertEqual(english?.languageID, "en")
        XCTAssertEqual(english?.isApproximate, true)
        let none = await detector.detect("12345 !!!")
        XCTAssertNil(none)
        let empty = await detector.detect("   ")
        XCTAssertNil(empty)
    }
}
