import Foundation
import XCTest
#if canImport(LingoKey)
@testable import LingoKey
#else
@testable import LingoKeyCore
#endif

final class PhrasebookEngineTests: XCTestCase {
    private func makeEngine() -> OfflinePhrasebookEngine {
        OfflinePhrasebookEngine()
    }

    private func request(_ text: String, _ source: String, _ target: String, style: TranslationStyle = .natural) -> EngineTranslationRequest {
        EngineTranslationRequest(requestID: UUID(), text: text, sourceLanguageID: source, targetLanguageID: target, style: style)
    }

    func testBundledDatasetLoadsAndIsLicensedForUse() throws {
        let dataset = try PhrasebookDataset.bundled()
        XCTAssertEqual(dataset.license, "CC0-1.0")
        XCTAssertTrue(dataset.provenance.contains("Project-authored"))
        XCTAssertTrue(dataset.reviewStatus.contains("Not native-speaker validated"))
        XCTAssertGreaterThanOrEqual(dataset.entries.count, 60)
        XCTAssertEqual(Set(dataset.languageIDs), ["en", "ar", "ar-IQ"])
        let ids = dataset.entries.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count, "Entry ids must be unique")
        XCTAssertNotNil(PhrasebookDataset.bundledByteSize())
    }

    func testNoDuplicateNormalizedKeysWithinAnyLanguage() throws {
        let dataset = try PhrasebookDataset.bundled()
        for languageID in dataset.languageIDs {
            var seen: [String: String] = [:]
            for entry in dataset.entries {
                guard let text = entry.texts[languageID] else { continue }
                let key = TextUtilities.normalizedForLookup(text)
                XCTAssertFalse(key.isEmpty, "Empty normalized key for \(entry.id)")
                if let existing = seen[key] {
                    XCTFail("Duplicate normalized \(languageID) key '\(key)' in \(existing) and \(entry.id)")
                }
                seen[key] = entry.id
            }
        }
    }

    func testEnglishToModernStandardArabic() async throws {
        let engine = makeEngine()
        let output = try await engine.translate(request("Hello", "en", "ar"))
        XCTAssertEqual(output.text, "مرحبا")
        XCTAssertEqual(output.notices, [.phrasebookLimited])
    }

    func testEnglishToIraqiArabicIsMarkedExperimental() async throws {
        let engine = makeEngine()
        let output = try await engine.translate(request("How are you?", "en", "ar-IQ"))
        XCTAssertEqual(output.text, "شلونك؟")
        XCTAssertTrue(output.notices.contains(.phrasebookLimited))
        XCTAssertTrue(output.notices.contains(.iraqiExperimental))
    }

    func testModernStandardAndIraqiTargetsDifferWhereCurated() async throws {
        let engine = makeEngine()
        let msa = try await engine.translate(request("Where is the bathroom?", "en", "ar"))
        let iraqi = try await engine.translate(request("Where is the bathroom?", "en", "ar-IQ"))
        XCTAssertEqual(msa.text, "أين الحمام؟")
        XCTAssertEqual(iraqi.text, "وين الحمام؟")
        XCTAssertNotEqual(msa.text, iraqi.text)
    }

    func testIraqiSourceTranslatesToEnglish() async throws {
        let engine = makeEngine()
        let output = try await engine.translate(request("شلونك؟", "ar-IQ", "en"))
        XCTAssertEqual(output.text, "How are you?")
        XCTAssertTrue(output.notices.contains(.iraqiExperimental))
    }

    func testIraqiOnlyPhraseIsNotClaimedForModernStandard() async throws {
        let engine = makeEngine()
        do {
            _ = try await engine.translate(request("شلونك؟", "ar", "en"))
            XCTFail("Expected phraseNotFound")
        } catch let error as TranslationError {
            XCTAssertEqual(error, .phraseNotFound)
        }
    }

    func testUnknownPhraseDoesNotFallBackToWordByWord() async throws {
        let engine = makeEngine()
        do {
            _ = try await engine.translate(request("This sentence is not in the curated dataset at all.", "en", "ar"))
            XCTFail("Expected phraseNotFound")
        } catch let error as TranslationError {
            XCTAssertEqual(error, .phraseNotFound)
        }
    }

    func testLookupNormalizesCaseWhitespacePunctuationAndArabicDiacritics() async throws {
        let engine = makeEngine()
        let shouts = try await engine.translate(request("  HELLO!  ", "en", "ar"))
        XCTAssertEqual(shouts.text, "مرحبا")

        let diacritized = try await engine.translate(request("مَرْحَبًا", "ar", "en"))
        XCTAssertEqual(diacritized.text, "Hello")

        let tatweel = try await engine.translate(request("مــرحبا", "ar", "en"))
        XCTAssertEqual(tatweel.text, "Hello")
    }

    func testUnsupportedStyleIsRejectedExplicitly() async throws {
        let engine = makeEngine()
        for style in [TranslationStyle.casual, .formal, .slang, .literal] {
            do {
                _ = try await engine.translate(request("Hello", "en", "ar", style: style))
                XCTFail("Expected styleUnsupported for \(style)")
            } catch let error as TranslationError {
                XCTAssertEqual(error, .styleUnsupported(style: style, engineName: "Offline Phrasebook"))
            }
        }
    }

    func testEmptyTextIsRejected() async throws {
        let engine = makeEngine()
        do {
            _ = try await engine.translate(request("   ", "en", "ar"))
            XCTFail("Expected emptyText")
        } catch let error as TranslationError {
            XCTAssertEqual(error, .emptyText)
        }
    }

    func testArabicToEnglishModernStandard() async throws {
        let engine = makeEngine()
        let output = try await engine.translate(request("أين المطار؟", "ar", "en"))
        XCTAssertEqual(output.text, "Where is the airport?")
    }

    func testCapabilitiesOnlyCoverDatasetLanguages() async throws {
        let engine = makeEngine()
        let caps = await engine.capabilities(for: LanguagePair(sourceID: "en", targetID: "ar"))
        XCTAssertEqual(caps.sourceLanguageIDs, ["en", "ar", "ar-IQ"])
        XCTAssertEqual(caps.supportedStyles, [.natural])
        XCTAssertEqual(caps.quality, .phrasebookOnly)
        XCTAssertFalse(caps.requiresDownload)
        XCTAssertTrue(caps.isKeyboardUsable)
        XCTAssertFalse(caps.sourceLanguageIDs.contains("fr"))
        let availability = await engine.availability()
        XCTAssertEqual(availability, .ready)
    }

    func testMissingResourceReportsUnavailableInsteadOfCrashing() async {
        let engine = OfflinePhrasebookEngine(loader: { throw PhrasebookError.resourceMissing })
        let availability = await engine.availability()
        XCTAssertEqual(availability, .unavailable("The bundled phrasebook could not be loaded."))
        do {
            _ = try await engine.translate(request("Hello", "en", "ar"))
            XCTFail("Expected engineUnavailable")
        } catch let error as TranslationError {
            if case .engineUnavailable(let id, _) = error {
                XCTAssertEqual(id, OfflinePhrasebookEngine.engineID)
            } else {
                XCTFail("Unexpected error: \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testLookupStaysFast() async throws {
        let engine = makeEngine()
        // Warm the lazy index once, then measure repeated lookups synchronously.
        _ = try await engine.translate(request("Hello", "en", "ar"))
        let start = DispatchTime.now().uptimeNanoseconds
        let iterations = 200
        for _ in 0..<iterations {
            _ = try await engine.translate(request("Where is the airport?", "en", "ar"))
        }
        let elapsedMs = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000.0
        // Extremely generous bound for CI debugging; real performance targets
        // are measured on device with Instruments (see docs/PERFORMANCE.md).
        XCTAssertLessThan(elapsedMs / Double(iterations), 5.0)
    }
}
