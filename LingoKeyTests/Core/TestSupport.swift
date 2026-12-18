import Foundation
import XCTest
#if canImport(LingoKey)
@testable import LingoKey
#else
@testable import LingoKeyCore
#endif

// MARK: - Detector mock

final class MockDetector: LanguageDetector, @unchecked Sendable {
    private let lock = NSLock()
    private var result: LanguageDetectionResult?
    private var delay: UInt64 = 0
    private var _calls: [String] = []

    init(result: LanguageDetectionResult? = nil) {
        self.result = result
    }

    func setResult(_ result: LanguageDetectionResult?) {
        lock.lock(); self.result = result; lock.unlock()
    }

    func setDelay(_ nanoseconds: UInt64) {
        lock.lock(); self.delay = nanoseconds; lock.unlock()
    }

    var calls: [String] {
        lock.lock(); defer { lock.unlock() }; return _calls
    }

    func detect(_ text: String) async -> LanguageDetectionResult? {
        let snapshot = lock.withLock { () -> (LanguageDetectionResult?, UInt64) in
            _calls.append(text)
            return (result, delay)
        }
        if snapshot.1 > 0 {
            try? await Task.sleep(nanoseconds: snapshot.1)
        }
        return snapshot.0
    }
}

// MARK: - Engine mock

final class MockEngine: TranslationEngine, @unchecked Sendable {
    let id: String
    let displayName: String
    let kind: EngineKind
    let isOffline: Bool
    let engineDescription = "Mock engine for tests"

    private let lock = NSLock()
    private var _capabilities: EngineCapabilities
    private var _availability: EngineAvailability
    private var _output = EngineTranslationOutput(text: "translated")
    private var _error: Error?
    private var _delayNanoseconds: UInt64 = 0
    private var _ignoresCancellation = false
    private var _calls: [EngineTranslationRequest] = []
    private var _cancelAllCount = 0
    private var _delayByText: [String: UInt64] = [:]
    private var _outputByText: [String: EngineTranslationOutput] = [:]
    private var _errorByText: [String: Error] = [:]

    init(
        id: String = "mock.engine",
        displayName: String = "Mock Engine",
        kind: EngineKind = .phrasebook,
        isOffline: Bool = true,
        capabilities: EngineCapabilities? = nil,
        availability: EngineAvailability = .ready
    ) {
        self.id = id
        self.displayName = displayName
        self.kind = kind
        self.isOffline = isOffline
        self._availability = availability
        self._capabilities = capabilities ?? EngineCapabilities(
            sourceLanguageIDs: ["en", "ar", "ar-IQ"],
            targetLanguageIDs: ["en", "ar", "ar-IQ"],
            supportedStyles: [.natural],
            quality: .phrasebookOnly,
            requiresDownload: false,
            isKeyboardUsable: true,
            notes: "mock"
        )
    }

    var calls: [EngineTranslationRequest] {
        lock.lock(); defer { lock.unlock() }; return _calls
    }

    var callCount: Int { calls.count }

    var cancelAllCount: Int {
        lock.lock(); defer { lock.unlock() }; return _cancelAllCount
    }

    func configure(
        capabilities: EngineCapabilities? = nil,
        availability: EngineAvailability? = nil,
        output: EngineTranslationOutput? = nil,
        error: Error? = nil,
        delayNanoseconds: UInt64? = nil,
        ignoresCancellation: Bool? = nil
    ) {
        lock.lock()
        if let capabilities { _capabilities = capabilities }
        if let availability { _availability = availability }
        if let output { _output = output }
        if let error { _error = error } else if output != nil { _error = nil }
        if let delayNanoseconds { _delayNanoseconds = delayNanoseconds }
        if let ignoresCancellation { _ignoresCancellation = ignoresCancellation }
        lock.unlock()
    }

    func setDelay(_ nanoseconds: UInt64, forText text: String) {
        lock.lock(); _delayByText[text] = nanoseconds; lock.unlock()
    }

    func setOutput(_ output: EngineTranslationOutput, forText text: String) {
        lock.lock(); _outputByText[text] = output; lock.unlock()
    }

    func setError(_ error: Error, forText text: String) {
        lock.lock(); _errorByText[text] = error; lock.unlock()
    }

    func availability() async -> EngineAvailability {
        lock.withLock { _availability }
    }

    func capabilities(for pair: LanguagePair) async -> EngineCapabilities {
        lock.withLock { _capabilities }
    }

    func translate(_ request: EngineTranslationRequest) async throws -> EngineTranslationOutput {
        let snapshot = lock.withLock { () -> (UInt64, Bool, EngineTranslationOutput, Error?) in
            _calls.append(request)
            let delay = _delayByText[request.text] ?? _delayNanoseconds
            let ignores = _ignoresCancellation
            let output = _outputByText[request.text] ?? _output
            let error = _errorByText[request.text] ?? _error
            return (delay, ignores, output, error)
        }
        let delay = snapshot.0
        let ignores = snapshot.1
        let output = snapshot.2
        let error = snapshot.3

        if delay > 0 {
            if ignores {
                // Simulates a stubborn engine that does not cooperate with
                // cancellation so the manager's stale-result guard is exercised.
                try? await Task.sleep(nanoseconds: delay)
            } else {
                var remaining = delay
                while remaining > 0 {
                    try Task.checkCancellation()
                    let step = min(remaining, 2_000_000)
                    try await Task.sleep(nanoseconds: step)
                    remaining -= step
                }
            }
        }
        if !ignores {
            try Task.checkCancellation()
        }
        if let error { throw error }
        return output
    }

    func cancelAll() async {
        lock.withLock { _cancelAllCount += 1 }
    }
}

// MARK: - Helpers

enum TestSupport {
    static func makeCapabilities(
        sources: Set<String> = ["en", "ar", "ar-IQ"],
        targets: Set<String> = ["en", "ar", "ar-IQ"],
        styles: Set<TranslationStyle> = [.natural],
        quality: TranslationQuality = .phrasebookOnly,
        requiresDownload: Bool = false,
        keyboardUsable: Bool = true
    ) -> EngineCapabilities {
        EngineCapabilities(
            sourceLanguageIDs: sources,
            targetLanguageIDs: targets,
            supportedStyles: styles,
            quality: quality,
            requiresDownload: requiresDownload,
            isKeyboardUsable: keyboardUsable,
            notes: "test"
        )
    }

    static func makeTemporaryDirectory(_ name: String = "LingoKeyTests") throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func waitFor(
        timeoutNanoseconds: UInt64 = 2_000_000_000,
        intervalNanoseconds: UInt64 = 2_000_000,
        _ condition: () async -> Bool
    ) async -> Bool {
        var elapsed: UInt64 = 0
        while elapsed < timeoutNanoseconds {
            if await condition() { return true }
            try? await Task.sleep(nanoseconds: intervalNanoseconds)
            elapsed += intervalNanoseconds
        }
        return await condition()
    }
}
