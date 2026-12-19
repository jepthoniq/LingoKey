import Foundation
import Dispatch

/// Coordinates detection, routing, cancellation, stale-result prevention,
/// timeouts, and a small in-memory cache. It is an actor so callers can use it
/// from the app, the keyboard, or tests without blocking the main thread.
public actor TranslationManager {
    private let registry: EngineRegistry
    private let detector: any LanguageDetector
    private let maxCharacters: Int
    private let timeoutNanoseconds: UInt64

    private let cacheLimit = 16
    private var cache: [String: TranslationResult] = [:]
    private var cacheKeyOrder: [String] = []

    private var generation: Int = 0
    private var currentTask: Task<TranslationResult, Error>?

    public init(
        registry: EngineRegistry,
        detector: any LanguageDetector,
        maxCharacters: Int = TranslationLimits.maxCharacters,
        timeoutNanoseconds: UInt64 = 20_000_000_000
    ) {
        self.registry = registry
        self.detector = detector
        self.maxCharacters = maxCharacters
        self.timeoutNanoseconds = timeoutNanoseconds
    }

    // MARK: Public API

    public func detectLanguage(for text: String) async -> LanguageDetectionResult? {
        let trimmed = TextUtilities.trimmed(text)
        guard !trimmed.isEmpty else { return nil }
        return await detector.detect(trimmed)
    }

    public func routes(for pair: LanguagePair, style: TranslationStyle = .natural, preferredEngineID: String? = nil) async -> [EngineRoute] {
        await registry.routes(for: pair, style: style, preferredEngineID: preferredEngineID)
    }

    /// Cancels any earlier request and returns only this request's result.
    /// If a later request supersedes this one, this call throws `.stale`.
    public func translate(_ request: TranslationRequest) async throws -> TranslationResult {
        try await performRequest(request, debounceNanoseconds: 0)
    }

    /// Deliberate debounce for workflows that opt into waiting before sending.
    /// Plain typing never calls this automatically.
    public func translateDebounced(_ request: TranslationRequest, debounceNanoseconds: UInt64) async throws -> TranslationResult {
        try await performRequest(request, debounceNanoseconds: debounceNanoseconds)
    }

    /// Cancels the in-flight request. Any awaiting caller receives `.stale`.
    public func cancelCurrent() {
        generation += 1
        currentTask?.cancel()
        currentTask = nil
    }

    /// Clears the in-memory result cache. Call on memory warnings.
    public func clearCache() {
        cache.removeAll(keepingCapacity: false)
        cacheKeyOrder.removeAll(keepingCapacity: false)
    }

    /// Internal hook used by tests to wait until an earlier request has been
    /// registered without exposing request contents.
    func testing_generation() -> Int { generation }

    // MARK: Implementation

    private func performRequest(_ request: TranslationRequest, debounceNanoseconds: UInt64) async throws -> TranslationResult {
        if Task.isCancelled { throw TranslationError.cancelled }

        generation += 1
        let myGeneration = generation
        currentTask?.cancel()
        currentTask = nil

        let trimmed = TextUtilities.trimmed(request.text)
        let cacheKey = makeCacheKey(request: request, trimmedText: trimmed)
        if let key = cacheKey, let cached = cache[key] {
            var copy = cached
            copy = TranslationResult(
                requestID: request.id,
                sourceText: cached.sourceText,
                translatedText: cached.translatedText,
                sourceLanguageID: cached.sourceLanguageID,
                targetLanguageID: cached.targetLanguageID,
                style: cached.style,
                engineID: cached.engineID,
                engineName: cached.engineName,
                quality: cached.quality,
                notices: cached.notices,
                durationMilliseconds: cached.durationMilliseconds
            )
            return copy
        }

        let registry = self.registry
        let detector = self.detector
        let maxCharacters = self.maxCharacters
        let timeoutNanoseconds = self.timeoutNanoseconds

        let task = Task<TranslationResult, Error> {
            if debounceNanoseconds > 0 {
                try await Task.sleep(nanoseconds: debounceNanoseconds)
            }
            try Task.checkCancellation()
            return try await Self.execute(
                request: request,
                trimmedText: trimmed,
                registry: registry,
                detector: detector,
                maxCharacters: maxCharacters,
                timeoutNanoseconds: timeoutNanoseconds
            )
        }
        currentTask = task

        do {
            let result = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: {
                task.cancel()
            }
            guard myGeneration == generation else {
                throw TranslationError.stale
            }
            currentTask = nil
            if let key = makeCacheKey(request: request, trimmedText: trimmed), trimmed.count <= 500 {
                storeInCache(result, for: key)
            }
            return result
        } catch {
            if myGeneration != generation {
                throw TranslationError.stale
            }
            currentTask = nil
            if error is CancellationError {
                throw TranslationError.cancelled
            }
            if let translationError = error as? TranslationError {
                throw translationError
            }
            throw TranslationError.engineFailed(error.localizedDescription)
        }
    }

    private func makeCacheKey(request: TranslationRequest, trimmedText: String) -> String? {
        guard !trimmedText.isEmpty else { return nil }
        return [
            request.sourceLanguageID ?? "auto",
            request.targetLanguageID,
            request.style.rawValue,
            request.preferredEngineID ?? "any",
            trimmedText
        ].joined(separator: "\u{1F}")
    }

    private func storeInCache(_ result: TranslationResult, for key: String) {
        if cache[key] == nil {
            cacheKeyOrder.append(key)
        }
        cache[key] = result
        while cacheKeyOrder.count > cacheLimit {
            let evicted = cacheKeyOrder.removeFirst()
            cache.removeValue(forKey: evicted)
        }
    }

    /// Runs independently of actor state so cancelling a task never blocks.
    private static func execute(
        request: TranslationRequest,
        trimmedText: String,
        registry: EngineRegistry,
        detector: any LanguageDetector,
        maxCharacters: Int,
        timeoutNanoseconds: UInt64
    ) async throws -> TranslationResult {
        guard !trimmedText.isEmpty else { throw TranslationError.emptyText }
        guard trimmedText.count <= maxCharacters else { throw TranslationError.textTooLong(maxCharacters: maxCharacters) }

        guard TranslationLanguage.language(for: request.targetLanguageID) != nil else {
            throw TranslationError.unsupportedLanguagePair(sourceID: request.sourceLanguageID ?? "auto", targetID: request.targetLanguageID)
        }

        let source: TranslationLanguage
        var notices: [TranslationNotice] = []
        if let sourceID = request.sourceLanguageID {
            guard let language = TranslationLanguage.language(for: sourceID) else {
                throw TranslationError.unsupportedLanguagePair(sourceID: sourceID, targetID: request.targetLanguageID)
            }
            source = language
        } else {
            guard let detection = await detector.detect(trimmedText),
                  let language = TranslationLanguage.language(for: detection.languageID) else {
                throw TranslationError.languageNotDetected
            }
            source = language
            if detection.isApproximate {
                notices.append(.detectedApproximately)
            }
        }

        let target = TranslationLanguage.language(for: request.targetLanguageID)!
        guard source.id != target.id else { throw TranslationError.sameLanguage }

        let pair = LanguagePair(sourceID: source.id, targetID: target.id)
        if let preferred = request.preferredEngineID, registry.engine(withID: preferred) == nil {
            throw TranslationError.engineUnavailable(engineID: preferred, reason: "المحرك المحدد غير متاح في هذا السياق.")
        }
        let routes = await registry.routes(for: pair, style: request.style, preferredEngineID: request.preferredEngineID)
        let pairRoutes = routes.filter { $0.supportsPair }
        guard !pairRoutes.isEmpty else {
            throw TranslationError.unsupportedLanguagePair(sourceID: source.id, targetID: target.id)
        }
        let usableRoutes = pairRoutes.filter { $0.availability.isUsable }
        guard !usableRoutes.isEmpty else {
            let reason = pairRoutes.compactMap { route -> String? in
                if case .unavailable(let reason) = route.availability { return reason }
                return nil
            }.first ?? "لا يوجد محرك متاح حاليًا."
            throw TranslationError.engineUnavailable(engineID: pairRoutes.first?.engineID, reason: reason)
        }
        let styleRoutes = usableRoutes.filter { $0.supportsStyle }
        guard !styleRoutes.isEmpty else {
            let engineName = usableRoutes.max(by: { $0.score < $1.score })?.engineName ?? "المحرك المحدد"
            throw TranslationError.styleUnsupported(style: request.style, engineName: engineName)
        }
        let rankedRoutes = styleRoutes.enumerated().sorted { lhs, rhs in
            if lhs.element.score != rhs.element.score {
                return lhs.element.score > rhs.element.score
            }
            return lhs.offset < rhs.offset
        }.map(\.element)
        guard !rankedRoutes.isEmpty else {
            throw TranslationError.noEngineAvailable(sourceID: source.id, targetID: target.id)
        }

        let engineRequest = EngineTranslationRequest(
            requestID: request.id,
            text: trimmedText,
            sourceLanguageID: source.id,
            targetLanguageID: target.id,
            style: request.style
        )

        // Try the best route, then the next ones only when no engine was
        // forced. The result names the engine that actually answered and adds
        // an explicit fallback notice, so this is never a silent switch. If
        // every route fails, report the top-ranked engine's error instead of a
        // secondary phrasebook miss.
        var firstError: TranslationError?
        for (index, route) in rankedRoutes.enumerated() {
            guard let engine = registry.engine(withID: route.engineID) else { continue }
            do {
                let start = DispatchTime.now().uptimeNanoseconds
                let output = try await runWithTimeout(
                    engine: engine,
                    request: engineRequest,
                    timeoutNanoseconds: timeoutNanoseconds
                )
                let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000.0

                var resultNotices = notices
                for notice in output.notices where !resultNotices.contains(notice) {
                    resultNotices.append(notice)
                }
                if index > 0 {
                    resultNotices.append(.fallbackEngine)
                }

                return TranslationResult(
                    requestID: request.id,
                    sourceText: trimmedText,
                    translatedText: output.text,
                    sourceLanguageID: source.id,
                    targetLanguageID: target.id,
                    style: request.style,
                    engineID: engine.id,
                    engineName: engine.displayName,
                    quality: route.capabilities.quality,
                    notices: resultNotices,
                    durationMilliseconds: elapsed
                )
            } catch let error as TranslationError {
                if error == .cancelled || error == .timedOut {
                    throw error
                }
                if firstError == nil {
                    firstError = error
                }
                if request.preferredEngineID != nil {
                    throw error
                }
            } catch is CancellationError {
                throw TranslationError.cancelled
            } catch {
                let wrapped = TranslationError.engineFailed(error.localizedDescription)
                if firstError == nil {
                    firstError = wrapped
                }
                if request.preferredEngineID != nil {
                    throw wrapped
                }
            }
        }
        throw firstError ?? .noEngineAvailable(sourceID: source.id, targetID: target.id)
    }

    private static func runWithTimeout(
        engine: any TranslationEngine,
        request: EngineTranslationRequest,
        timeoutNanoseconds: UInt64
    ) async throws -> EngineTranslationOutput {
        do {
            return try await withThrowingTaskGroup(of: EngineTranslationOutput.self) { group in
                group.addTask {
                    try await engine.translate(request)
                }
                group.addTask {
                    try await Task.sleep(nanoseconds: timeoutNanoseconds)
                    throw TranslationError.timedOut
                }
                defer { group.cancelAll() }
                guard let first = try await group.next() else {
                    throw TranslationError.engineFailed("لم يُرجع المحرك أي نتيجة.")
                }
                return first
            }
        } catch let error as TranslationError where error == .timedOut {
            await engine.cancelAll()
            throw error
        } catch is CancellationError {
            await engine.cancelAll()
            throw TranslationError.cancelled
        }
    }
}
