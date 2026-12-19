import Foundation
import XCTest
#if canImport(LingoKey)
@testable import LingoKey
#else
@testable import LingoKeyCore
#endif

final class TranslationManagerTests: XCTestCase {
    private func makeManager(
        engine: MockEngine,
        detector: MockDetector = MockDetector(result: LanguageDetectionResult(languageID: "en", confidence: 0.9)),
        timeoutNanoseconds: UInt64 = 3_000_000_000
    ) -> TranslationManager {
        TranslationManager(
            registry: EngineRegistry(engines: [engine]),
            detector: detector,
            timeoutNanoseconds: timeoutNanoseconds
        )
    }

    private func request(
        _ text: String = "Hello",
        source: String? = "en",
        target: String = "ar",
        style: TranslationStyle = .natural,
        engine: String? = nil
    ) -> TranslationRequest {
        TranslationRequest(text: text, sourceLanguageID: source, targetLanguageID: target, style: style, preferredEngineID: engine)
    }

    // MARK: Routing and results

    func testExplicitSourceUsesEngineAndDoesNotCallDetector() async throws {
        let engine = MockEngine(id: "offline.phrasebook", displayName: "Offline Phrasebook")
        engine.configure(output: EngineTranslationOutput(text: "مرحبا", notices: [.phrasebookLimited]))
        let detector = MockDetector(result: nil)
        let manager = makeManager(engine: engine, detector: detector)

        let result = try await manager.translate(request())
        XCTAssertEqual(result.translatedText, "مرحبا")
        XCTAssertEqual(result.sourceLanguageID, "en")
        XCTAssertEqual(result.targetLanguageID, "ar")
        XCTAssertEqual(result.engineID, "offline.phrasebook")
        XCTAssertEqual(result.engineName, "Offline Phrasebook")
        XCTAssertEqual(result.quality, .phrasebookOnly)
        XCTAssertEqual(result.notices, [.phrasebookLimited])
        XCTAssertTrue(result.isLimited)
        XCTAssertEqual(detector.calls.count, 0)
        XCTAssertEqual(engine.callCount, 1)
    }

    func testAutoDetectionProvidesSourceAndApproximateNotice() async throws {
        let engine = MockEngine()
        engine.configure(output: EngineTranslationOutput(text: "Hello", notices: [.phrasebookLimited]))
        let detector = MockDetector(result: LanguageDetectionResult(languageID: "ar", confidence: 0.55, isApproximate: true))
        let manager = makeManager(engine: engine, detector: detector)

        let result = try await manager.translate(request("مرحبا", source: nil, target: "en"))
        XCTAssertEqual(result.sourceLanguageID, "ar")
        XCTAssertTrue(result.notices.contains(.detectedApproximately))
        XCTAssertTrue(result.notices.contains(.phrasebookLimited))
        XCTAssertEqual(detector.calls, ["مرحبا"])
    }

    func testDetectionFailureIsExplicit() async {
        let engine = MockEngine()
        let manager = makeManager(engine: engine, detector: MockDetector(result: nil))
        await assertThrows(request("???", source: nil, target: "en"), from: manager, equals: .languageNotDetected)
    }

    func testGeneralEngineQualityAndNotices() async throws {
        let engine = MockEngine(id: "apple.system", displayName: "System Translation", kind: .system)
        engine.configure(
            capabilities: TestSupport.makeCapabilities(quality: .general, requiresDownload: true, keyboardUsable: false),
            availability: .needsDownload("Languages not downloaded"),
            output: EngineTranslationOutput(text: "general output", notices: [.systemNeedsDownload])
        )
        let manager = makeManager(engine: engine)
        let result = try await manager.translate(request("Good morning", target: "ar"))
        XCTAssertEqual(result.quality, .general)
        XCTAssertFalse(result.isLimited)
        XCTAssertEqual(result.engineID, "apple.system")
        XCTAssertTrue(result.notices.contains(.systemNeedsDownload))
    }

    func testLimitedPhrasebookResultKeepsLimitedQuality() async throws {
        let engine = MockEngine()
        engine.configure(output: EngineTranslationOutput(text: "مرحبا", notices: [.phrasebookLimited]))
        let manager = makeManager(engine: engine)
        let result = try await manager.translate(request("Hello", target: "ar"))
        XCTAssertEqual(result.quality, .phrasebookOnly)
        XCTAssertTrue(result.isLimited)
        XCTAssertTrue(result.notices.contains(.phrasebookLimited))
    }

    // MARK: Validation and error states

    func testEmptyAndOversizedTextRejected() async {
        let engine = MockEngine()
        let manager = makeManager(engine: engine)
        await assertThrows(request("   \n ", target: "ar"), from: manager, equals: .emptyText)
        let long = String(repeating: "a", count: TranslationLimits.maxCharacters + 1)
        await assertThrows(request(long, target: "ar"), from: manager, equals: .textTooLong(maxCharacters: TranslationLimits.maxCharacters))
        XCTAssertEqual(engine.callCount, 0)
    }

    func testSameLanguageRejected() async {
        let engine = MockEngine()
        let manager = makeManager(engine: engine)
        await assertThrows(request("Hello", source: "en", target: "en"), from: manager, equals: .sameLanguage)
    }

    func testUnknownTargetLanguageRejected() async {
        let engine = MockEngine()
        let manager = makeManager(engine: engine)
        do {
            _ = try await manager.translate(request("Hello", source: "en", target: "xx"))
            XCTFail("Expected unsupportedLanguagePair")
        } catch let error as TranslationError {
            guard case .unsupportedLanguagePair = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testUnsupportedPairWhenEngineDoesNotCoverIt() async {
        let engine = MockEngine(capabilities: TestSupport.makeCapabilities(sources: ["en"], targets: ["en"]))
        let manager = makeManager(engine: engine)
        await assertThrows(request("Hello", source: "en", target: "fr"), from: manager, equals: .unsupportedLanguagePair(sourceID: "en", targetID: "fr"))
    }

    func testUnavailableEngineProducesEngineUnavailable() async {
        let engine = MockEngine()
        engine.configure(availability: .unavailable("Missing model"))
        let manager = makeManager(engine: engine)
        await assertThrows(request(), from: manager, equals: .engineUnavailable(engineID: "mock.engine", reason: "Missing model"))
    }

    func testUnsupportedStyleProducesStyleError() async {
        let engine = MockEngine()
        let manager = makeManager(engine: engine)
        await assertThrows(request(style: .formal), from: manager, equals: .styleUnsupported(style: .formal, engineName: "Mock Engine"))
        XCTAssertEqual(engine.callCount, 0)
    }

    func testMissingPreferredEngineIsReported() async {
        let engine = MockEngine()
        let manager = makeManager(engine: engine)
        await assertThrows(
            request(engine: "apple.system"),
            from: manager,
            equals: .engineUnavailable(engineID: "apple.system", reason: "المحرك المحدد غير متاح في هذا السياق.")
        )
    }

    func testEngineFailureIsWrappedWithoutLosingTranslationErrors() async {
        let engine = MockEngine()
        engine.configure(error: TranslationError.phraseNotFound)
        let manager = makeManager(engine: engine)
        await assertThrows(request(), from: manager, equals: .phraseNotFound)

        let other = MockEngine()
        other.configure(error: NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "boom"]))
        let otherManager = makeManager(engine: other)
        do {
            _ = try await otherManager.translate(request())
            XCTFail("Expected engineFailed")
        } catch let error as TranslationError {
            if case .engineFailed(let message) = error {
                XCTAssertTrue(message.contains("boom"))
            } else {
                XCTFail("Unexpected error: \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: Multi-engine fallback

    func testFailingPrimaryFallsBackToNextEngineWithNotice() async throws {
        let primary = MockEngine(id: "first.engine", displayName: "First", kind: .webService, isOffline: false)
        primary.configure(
            capabilities: TestSupport.makeCapabilities(quality: .general),
            error: TranslationError.engineFailed("HTTP 429")
        )
        let fallback = MockEngine(id: "second.engine", displayName: "Second", kind: .webService, isOffline: false)
        fallback.configure(
            capabilities: TestSupport.makeCapabilities(quality: .general),
            output: EngineTranslationOutput(text: "مرحبا")
        )
        let manager = TranslationManager(
            registry: EngineRegistry(engines: [primary, fallback]),
            detector: MockDetector(result: LanguageDetectionResult(languageID: "en", confidence: 0.9))
        )

        let result = try await manager.translate(request("Hello", target: "ar"))
        XCTAssertEqual(result.translatedText, "مرحبا")
        XCTAssertEqual(result.engineID, "second.engine")
        XCTAssertEqual(result.engineName, "Second")
        XCTAssertEqual(result.quality, .general)
        XCTAssertTrue(result.notices.contains(.fallbackEngine))
        XCTAssertEqual(primary.callCount, 1)
        XCTAssertEqual(fallback.callCount, 1)
    }

    func testForcedEngineDoesNotFallBackAndKeepsItsError() async {
        let primary = MockEngine(id: "first.engine", displayName: "First", kind: .webService, isOffline: false)
        primary.configure(
            capabilities: TestSupport.makeCapabilities(quality: .general),
            error: TranslationError.engineFailed("HTTP 429")
        )
        let fallback = MockEngine(id: "second.engine", displayName: "Second", kind: .webService, isOffline: false)
        fallback.configure(
            capabilities: TestSupport.makeCapabilities(quality: .general),
            output: EngineTranslationOutput(text: "مرحبا")
        )
        let manager = TranslationManager(
            registry: EngineRegistry(engines: [primary, fallback]),
            detector: MockDetector(result: LanguageDetectionResult(languageID: "en", confidence: 0.9))
        )

        await assertThrows(
            request("Hello", target: "ar", engine: "first.engine"),
            from: manager,
            equals: .engineFailed("HTTP 429")
        )
        XCTAssertEqual(primary.callCount, 1)
        XCTAssertEqual(fallback.callCount, 0)
    }

    func testAllEnginesFailingReportsPrimaryError() async {
        let primary = MockEngine(id: "first.engine", displayName: "First", kind: .webService, isOffline: false)
        primary.configure(
            capabilities: TestSupport.makeCapabilities(quality: .general),
            error: TranslationError.engineFailed("HTTP 429")
        )
        let fallback = MockEngine(id: "second.engine", displayName: "Second", kind: .webService, isOffline: false)
        fallback.configure(
            capabilities: TestSupport.makeCapabilities(quality: .general),
            error: TranslationError.phraseNotFound
        )
        let manager = TranslationManager(
            registry: EngineRegistry(engines: [primary, fallback]),
            detector: MockDetector(result: LanguageDetectionResult(languageID: "en", confidence: 0.9))
        )

        await assertThrows(
            request("Hello", target: "ar"),
            from: manager,
            equals: .engineFailed("HTTP 429")
        )
        XCTAssertEqual(primary.callCount, 1)
        XCTAssertEqual(fallback.callCount, 1)
    }

    // MARK: Cancellation, stale results, timeout, debounce

    func testNewerRequestSupersedesOlderEvenWhenEngineIgnoresCancellation() async throws {
        let engine = MockEngine()
        engine.setDelay(180_000_000, forText: "slow")
        engine.setDelay(5_000_000, forText: "fast")
        engine.setOutput(EngineTranslationOutput(text: "slow-result"), forText: "slow")
        engine.setOutput(EngineTranslationOutput(text: "fast-result"), forText: "fast")
        engine.configure(ignoresCancellation: true)
        let manager = makeManager(engine: engine)

        let slowTask = Task { try await manager.translate(self.request("slow")) }
        let started = await TestSupport.waitFor { await manager.testing_generation() >= 1 && engine.callCount >= 1 }
        XCTAssertTrue(started)

        let fastResult = try await manager.translate(request("fast"))
        XCTAssertEqual(fastResult.translatedText, "fast-result")

        do {
            _ = try await slowTask.value
            XCTFail("The superseded request must not return a result")
        } catch let error as TranslationError {
            XCTAssertEqual(error, .stale)
        }
    }

    func testCallerCancellationProducesCancelledError() async {
        let engine = MockEngine()
        engine.configure(delayNanoseconds: 800_000_000)
        let manager = makeManager(engine: engine)

        let task = Task { try await manager.translate(self.request("slow")) }
        let started = await TestSupport.waitFor { engine.callCount >= 1 }
        XCTAssertTrue(started)
        task.cancel()

        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch let error as TranslationError {
            XCTAssertEqual(error, .cancelled)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testCancelCurrentInvalidatesInFlightRequest() async {
        let engine = MockEngine()
        engine.configure(delayNanoseconds: 800_000_000)
        let manager = makeManager(engine: engine)

        let task = Task { try await manager.translate(self.request("slow")) }
        let started = await TestSupport.waitFor { engine.callCount >= 1 }
        XCTAssertTrue(started)
        await manager.cancelCurrent()

        do {
            _ = try await task.value
            XCTFail("Expected stale after cancelCurrent")
        } catch let error as TranslationError {
            XCTAssertEqual(error, .stale)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testTimeoutCallsEngineCancelAll() async {
        let engine = MockEngine()
        engine.configure(delayNanoseconds: 1_000_000_000)
        let manager = makeManager(engine: engine, timeoutNanoseconds: 40_000_000)
        do {
            _ = try await manager.translate(request())
            XCTFail("Expected timedOut")
        } catch let error as TranslationError {
            XCTAssertEqual(error, .timedOut)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertGreaterThanOrEqual(engine.cancelAllCount, 1)
    }

    func testDebouncedRequestIsReplacedBeforeReachingEngine() async throws {
        let engine = MockEngine()
        engine.setOutput(EngineTranslationOutput(text: "second-result"), forText: "second")
        let manager = makeManager(engine: engine)

        let firstTask = Task {
            try await manager.translateDebounced(self.request("first"), debounceNanoseconds: 150_000_000)
        }
        let registered = await TestSupport.waitFor { await manager.testing_generation() >= 1 }
        XCTAssertTrue(registered)
        try await Task.sleep(nanoseconds: 20_000_000)

        let second = try await manager.translate(request("second"))
        XCTAssertEqual(second.translatedText, "second-result")

        do {
            _ = try await firstTask.value
            XCTFail("Expected stale")
        } catch let error as TranslationError {
            XCTAssertEqual(error, .stale)
        }
        XCTAssertEqual(engine.calls.map(\.text), ["second"])
    }

    // MARK: In-memory cache

    func testCacheReturnsFreshRequestIDAndClearCacheForcesNewCall() async throws {
        let engine = MockEngine()
        engine.configure(output: EngineTranslationOutput(text: "cached"))
        let manager = makeManager(engine: engine)

        let firstRequest = request()
        let first = try await manager.translate(firstRequest)
        let secondRequest = request()
        let second = try await manager.translate(secondRequest)
        XCTAssertEqual(engine.callCount, 1)
        XCTAssertEqual(first.translatedText, "cached")
        XCTAssertEqual(second.translatedText, "cached")
        XCTAssertEqual(second.requestID, secondRequest.id)

        await manager.clearCache()
        _ = try await manager.translate(request())
        XCTAssertEqual(engine.callCount, 2)
    }

    func testCacheKeySeparatesLanguagesAndStyles() async throws {
        let engine = MockEngine()
        engine.configure(
            capabilities: TestSupport.makeCapabilities(
                sources: ["en"],
                targets: ["ar", "fr"],
                styles: [.natural, .formal]
            )
        )
        let manager = makeManager(engine: engine)
        _ = try await manager.translate(request("Hello", target: "ar"))
        _ = try await manager.translate(request("Hello", target: "fr"))
        _ = try await manager.translate(request("Hello", target: "ar", style: .formal))
        XCTAssertEqual(engine.callCount, 3)
    }

    // MARK: Helpers

    private func assertThrows(
        _ request: TranslationRequest,
        from manager: TranslationManager,
        equals expected: TranslationError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        do {
            _ = try await manager.translate(request)
            XCTFail("Expected \(expected) but translation succeeded", file: file, line: line)
        } catch let error as TranslationError {
            XCTAssertEqual(error, expected, file: file, line: line)
        } catch {
            XCTFail("Expected \(expected) but got \(error)", file: file, line: line)
        }
    }
}
