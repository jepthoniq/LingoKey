import Foundation
import SwiftUI
import Translation











@MainActor
public final class SystemTranslationCoordinator: ObservableObject {
    public struct PendingRequest {
        public let generation: Int
        public let request: TranslationRequest
        public let sourceLanguageID: String
        public let targetLanguageID: String
        public let notices: [TranslationNotice]
        public let continuation: CheckedContinuation<TranslationResult, Error>
    }

    @Published public private(set) var configuration: TranslationSession.Configuration?

    private var pending: PendingRequest?
    private var generation: Int = 0
    private var handledGeneration: Int = -1
    private var configuredSource: String?
    private var configuredTarget: String?

    public init() {}

    
    
    public func translate(
        request: TranslationRequest,
        sourceLanguageID: String,
        targetLanguageID: String,
        notices: [TranslationNotice]
    ) async throws -> TranslationResult {
        guard let source = TranslationLanguage.language(for: sourceLanguageID),
              let target = TranslationLanguage.language(for: targetLanguageID),
              let sourceApple = source.appleLanguageIdentifier,
              let targetApple = target.appleLanguageIdentifier else {
            throw TranslationError.systemTranslationUnavailable("هذه اللغة غير مدعومة في ترجمة Apple.")
        }
        let trimmed = TextUtilities.trimmed(request.text)
        guard !trimmed.isEmpty else { throw TranslationError.emptyText }
        guard trimmed.count <= TranslationLimits.maxCharacters else {
            throw TranslationError.textTooLong(maxCharacters: TranslationLimits.maxCharacters)
        }
        guard source.id != target.id else { throw TranslationError.sameLanguage }
        if Task.isCancelled { throw TranslationError.cancelled }

        cancelPending()

        generation += 1
        let myGeneration = generation
        let resolvedRequest = TranslationRequest(
            id: request.id,
            text: trimmed,
            sourceLanguageID: source.id,
            targetLanguageID: target.id,
            style: .natural,
            preferredEngineID: SystemTranslationEngine.engineID
        )

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<TranslationResult, Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: TranslationError.cancelled)
                    return
                }
                pending = PendingRequest(
                    generation: myGeneration,
                    request: resolvedRequest,
                    sourceLanguageID: source.id,
                    targetLanguageID: target.id,
                    notices: notices,
                    continuation: continuation
                )
                triggerConfiguration(sourceIdentifier: sourceApple, targetIdentifier: targetApple)
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.cancelIfPending(generation: myGeneration)
            }
        }
    }

    
    
    public func handle(session: TranslationSession) async {
        guard let current = pending else { return }
        guard current.generation != handledGeneration else { return }
        handledGeneration = current.generation

        let start = DispatchTime.now().uptimeNanoseconds
        do {
            let response = try await session.translate(current.request.text)
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000.0
            guard pending?.generation == current.generation else { return }
            pending = nil

            let notices = current.notices
            let result = TranslationResult(
                requestID: current.request.id,
                sourceText: current.request.text,
                translatedText: response.targetText,
                sourceLanguageID: current.sourceLanguageID,
                targetLanguageID: current.targetLanguageID,
                style: .natural,
                engineID: SystemTranslationEngine.engineID,
                engineName: "ترجمة Apple (النظام)",
                quality: .general,
                notices: notices,
                durationMilliseconds: elapsed
            )
            current.continuation.resume(returning: result)
        } catch {
            guard pending?.generation == current.generation else { return }
            pending = nil
            if error is CancellationError {
                current.continuation.resume(throwing: TranslationError.cancelled)
            } else {
                current.continuation.resume(
                    throwing: TranslationError.systemTranslationUnavailable("تعذّرت ترجمة النظام: \(error.localizedDescription)")
                )
            }
        }
    }

    
    public func cancelPending() {
        guard let pending else { return }
        self.pending = nil
        pending.continuation.resume(throwing: TranslationError.cancelled)
    }

    
    
    public func reset() {
        generation += 1
        cancelPending()
        configuration = nil
        configuredSource = nil
        configuredTarget = nil
        handledGeneration = -1
    }

    

    private func cancelIfPending(generation target: Int) {
        guard let pending, pending.generation == target else { return }
        self.pending = nil
        pending.continuation.resume(throwing: TranslationError.cancelled)
    }

    private func triggerConfiguration(sourceIdentifier: String, targetIdentifier: String) {
        let source = Locale.Language(identifier: sourceIdentifier)
        let target = Locale.Language(identifier: targetIdentifier)

        if var existing = configuration,
           configuredSource == sourceIdentifier,
           configuredTarget == targetIdentifier {
            
            
            existing.invalidate()
            configuration = existing
        } else {
            configuredSource = sourceIdentifier
            configuredTarget = targetIdentifier
            configuration = TranslationSession.Configuration(source: source, target: target)
        }
    }
}
