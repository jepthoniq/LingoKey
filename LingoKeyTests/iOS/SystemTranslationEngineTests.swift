import XCTest
@testable import LingoKey

final class SystemTranslationEngineTests: XCTestCase {
    func testEngineMetadataIsHonest() async {
        let engine = SystemTranslationEngine()
        XCTAssertEqual(engine.id, "apple.translation")
        XCTAssertEqual(engine.kind, .system)
        XCTAssertFalse(engine.isOffline)

        let capabilities = await engine.capabilities(
            for: LanguagePair(sourceID: "en", targetID: "ar")
        )
        XCTAssertEqual(capabilities.quality, .general)
        XCTAssertFalse(capabilities.isKeyboardUsable)
        XCTAssertTrue(capabilities.requiresDownload)
        XCTAssertEqual(capabilities.supportedStyles, [.natural])
        XCTAssertTrue(capabilities.sourceLanguageIDs.contains("en"))
        XCTAssertTrue(capabilities.sourceLanguageIDs.contains("ar"))
        // Experimental Iraqi Arabic has no Apple language identifier and must
        // never be advertised as system-translation capable.
        XCTAssertFalse(capabilities.sourceLanguageIDs.contains("ar-IQ"))
        XCTAssertFalse(capabilities.targetLanguageIDs.contains("ar-IQ"))
    }

    func testDirectTranslateRefusesWithoutSwiftUISession() async {
        let engine = SystemTranslationEngine()
        let request = EngineTranslationRequest(
            requestID: UUID(),
            text: "Hello",
            sourceLanguageID: "en",
            targetLanguageID: "ar",
            style: .natural
        )
        do {
            _ = try await engine.translate(request)
            XCTFail("The system adapter must never fabricate a result without a session.")
        } catch let error as TranslationError {
            XCTAssertEqual(error, .systemSessionRequired)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testIraqiArabicPairIsReportedUnavailable() async {
        let engine = SystemTranslationEngine()
        let availability = await engine.availability(
            for: LanguagePair(sourceID: "en", targetID: "ar-IQ")
        )
        guard case .unavailable(let reason) = availability else {
            XCTFail("Expected Iraqi Arabic to be unavailable from Apple Translation, got \(availability)")
            return
        }
        XCTAssertFalse(reason.isEmpty)
    }

    func testSimulatorReportsExplicitUnavailability() async {
        #if targetEnvironment(simulator)
        let engine = SystemTranslationEngine()
        let availability = await engine.availability()
        guard case .unavailable(let reason) = availability else {
            XCTFail("Apple Translation does not run in the Simulator; expected .unavailable.")
            return
        }
        XCTAssertTrue(reason.contains("Simulator"))
        #else
        // On a physical device the non-pair availability check reports ready
        // (pair-specific readiness comes from LanguageAvailability).
        let engine = SystemTranslationEngine()
        let availability = await engine.availability()
        XCTAssertEqual(availability, .ready)
        #endif
    }
}
