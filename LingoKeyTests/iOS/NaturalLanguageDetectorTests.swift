import XCTest
@testable import LingoKey

final class NaturalLanguageDetectorTests: XCTestCase {
    func testEmptyOrWhitespaceTextReturnsNil() async {
        let detector = NaturalLanguageDetector()
        let empty = await detector.detect("")
        let whitespace = await detector.detect("   \n\t ")
        XCTAssertNil(empty)
        XCTAssertNil(whitespace)
    }

    func testDetectsEnglishSentence() async {
        let detector = NaturalLanguageDetector()
        let result = await detector.detect("Where is the train station?")
        XCTAssertEqual(result?.languageID, "en")
    }

    func testArabicScriptMapsToModernStandardArabicNeverIraqi() async {
        let detector = NaturalLanguageDetector()
        let result = await detector.detect("أين محطة القطار من فضلك")
        XCTAssertEqual(result?.languageID, "ar")
        XCTAssertNotEqual(result?.languageID, "ar-IQ")
    }
}
