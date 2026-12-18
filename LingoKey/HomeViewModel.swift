import Foundation
import SwiftUI

@MainActor
final class HomeViewModel: ObservableObject {
    @Published var inputText: String = ""
    @Published private(set) var isTranslating: Bool = false
    @Published private(set) var result: TranslationResult?
    @Published var errorMessage: String?
    @Published private(set) var lastDetectedSourceID: String?
    @Published private(set) var lastWasAutoDetected: Bool = false

    private var task: Task<Void, Never>?
    private var requestToken = UUID()

    var trimmedInput: String {
        TextUtilities.trimmed(inputText)
    }

    var characterCount: Int {
        inputText.count
    }

    var canTranslate: Bool {
        !trimmedInput.isEmpty && !isTranslating
    }

    func clearError() {
        if errorMessage != nil {
            errorMessage = nil
        }
    }

    func cancel(coordinator: SystemTranslationCoordinator) {
        requestToken = UUID()
        task?.cancel()
        task = nil
        coordinator.cancelPending()
        isTranslating = false
    }

    func clearResult() {
        result = nil
    }

    func translate(model: AppModel, coordinator: SystemTranslationCoordinator) {
        let trimmed = trimmedInput
        guard !trimmed.isEmpty else {
            errorMessage = TranslationError.emptyText.errorDescription
            return
        }
        guard trimmed.count <= TranslationLimits.maxCharacters else {
            errorMessage = TranslationError.textTooLong(maxCharacters: TranslationLimits.maxCharacters).errorDescription
            return
        }

        task?.cancel()
        coordinator.cancelPending()
        let token = UUID()
        requestToken = token
        isTranslating = true
        errorMessage = nil

        let settings = model.settings
        let targetID = settings.targetLanguageID
        let style = settings.style
        let preferredEngineID = settings.preferredEngineID
        let autoDetect = settings.autoDetectSource
        let configuredSourceID = settings.sourceLanguageID

        task = Task { [weak self] in
            guard let self else { return }
            do {
                // 1. Resolve the source language (explicit, or detected off the main thread by the manager's detector).
                let sourceID: String
                var detectedApproximate = false
                if autoDetect {
                    guard let detection = await model.translationManager.detectLanguage(for: trimmed),
                          TranslationLanguage.language(for: detection.languageID) != nil else {
                        throw TranslationError.languageNotDetected
                    }
                    sourceID = detection.languageID
                    detectedApproximate = detection.isApproximate
                } else {
                    sourceID = configuredSourceID
                }

                guard let sourceLanguage = TranslationLanguage.language(for: sourceID),
                      let targetLanguage = TranslationLanguage.language(for: targetID) else {
                    throw TranslationError.unsupportedLanguagePair(sourceID: sourceID, targetID: targetID)
                }
                guard sourceLanguage.id != targetLanguage.id else {
                    throw TranslationError.sameLanguage
                }

                let pair = LanguagePair(sourceID: sourceLanguage.id, targetID: targetLanguage.id)
                let requestID = UUID()
                let selectedRoute = await model.registry.selectRoute(
                    for: pair,
                    style: style,
                    preferredEngineID: preferredEngineID
                )

                let translated: TranslationResult
                if let selectedRoute, selectedRoute.kind == .system {
                    // Apple's Translation framework is driven by SwiftUI's
                    // `.translationTask` via the coordinator. It is never used
                    // in the keyboard extension.
                    var notices: [TranslationNotice] = []
                    if case .needsDownload = selectedRoute.availability {
                        notices.append(.systemNeedsDownload)
                    }
                    if autoDetect && detectedApproximate {
                        notices.append(.detectedApproximately)
                    }
                    let request = TranslationRequest(
                        id: requestID,
                        text: trimmed,
                        sourceLanguageID: sourceLanguage.id,
                        targetLanguageID: targetLanguage.id,
                        style: .natural,
                        preferredEngineID: selectedRoute.engineID
                    )
                    translated = try await coordinator.translate(
                        request: request,
                        sourceLanguageID: sourceLanguage.id,
                        targetLanguageID: targetLanguage.id,
                        notices: notices
                    )
                } else {
                    // Phrasebook (or an error surfaced by TranslationManager:
                    // unavailable engine, unsupported pair, unsupported style,
                    // or unknown preferred engine). Passing the resolved source
                    // avoids running detection twice; we re-attach the
                    // approximate notice manually when needed.
                    let request = TranslationRequest(
                        id: requestID,
                        text: trimmed,
                        sourceLanguageID: sourceLanguage.id,
                        targetLanguageID: targetLanguage.id,
                        style: style,
                        preferredEngineID: preferredEngineID
                    )
                    let managerResult = try await model.translationManager.translate(request)
                    if autoDetect && detectedApproximate && !managerResult.notices.contains(.detectedApproximately) {
                        translated = TranslationResult(
                            requestID: managerResult.requestID,
                            sourceText: managerResult.sourceText,
                            translatedText: managerResult.translatedText,
                            sourceLanguageID: managerResult.sourceLanguageID,
                            targetLanguageID: managerResult.targetLanguageID,
                            style: managerResult.style,
                            engineID: managerResult.engineID,
                            engineName: managerResult.engineName,
                            quality: managerResult.quality,
                            notices: managerResult.notices + [.detectedApproximately],
                            durationMilliseconds: managerResult.durationMilliseconds
                        )
                    } else {
                        translated = managerResult
                    }
                }

                guard !Task.isCancelled, self.requestToken == token else { return }
                self.result = translated
                self.lastDetectedSourceID = sourceLanguage.id
                self.lastWasAutoDetected = autoDetect
                self.isTranslating = false
                model.recordHistoryIfEnabled(translated)
            } catch is CancellationError {
                guard self.requestToken == token else { return }
                self.isTranslating = false
            } catch let error as TranslationError {
                guard !Task.isCancelled, self.requestToken == token else { return }
                self.isTranslating = false
                if error == .cancelled || error == .stale {
                    return
                }
                self.errorMessage = error.errorDescription ?? "Translation failed."
            } catch {
                guard !Task.isCancelled, self.requestToken == token else { return }
                self.isTranslating = false
                self.errorMessage = error.localizedDescription
            }
        }
    }
}
