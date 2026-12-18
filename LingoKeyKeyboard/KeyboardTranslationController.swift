import Foundation

/// Keyboard-side translation state machine. All engine work happens inside
/// `TranslationManager` (an actor), never on the caller's main thread.
/// Requests supersede one another by generation and tasks are cancelled when
/// the user dismisses, cancels, or types again. Raw text is never logged or
/// stored by this type.
@MainActor
final class KeyboardTranslationController {
    enum State: Equatable {
        case idle
        case loading
        case result(TranslationResult, replaceableSource: String?)
        case error(message: String, badge: String)
    }

    var onStateChange: ((State) -> Void)?

    private(set) var state: State = .idle {
        didSet {
            if state != oldValue {
                onStateChange?(state)
            }
        }
    }

    private let manager: TranslationManager
    private var activeTask: Task<Void, Never>?
    private var generation: Int = 0

    init(manager: TranslationManager) {
        self.manager = manager
    }

    // MARK: Language detection (off the main thread through the actor)

    func detectLanguage(for text: String) async -> LanguageDetectionResult? {
        await manager.detectLanguage(for: text)
    }

    // MARK: Typed text

    /// Translates text before the cursor with the user-selected phrasebook
    /// source and target languages. The request carries the exact source text
    /// so the caller can verify it before offering Replace.
    func translateTyped(text: String, sourceLanguageID: String, targetLanguageID: String) {
        let replaceableSource = KeyboardTextExtractor.canReplaceSource(text) ? text : nil
        startRequest { [weak self] gen in
            guard let self else { return }
            let request = TranslationRequest(
                text: text,
                sourceLanguageID: sourceLanguageID,
                targetLanguageID: targetLanguageID,
                style: .natural,
                preferredEngineID: OfflinePhrasebookEngine.engineID
            )
            do {
                let result = try await self.manager.translate(request)
                guard !Task.isCancelled, self.isCurrent(gen) else { return }
                self.state = .result(result, replaceableSource: replaceableSource)
            } catch {
                self.finish(error: error, generation: gen)
            }
        }
    }

    // MARK: Clipboard text

    /// Translates clipboard text after detecting its language. Arabic-script
    /// text is tried first as Modern Standard Arabic and, only if that exact
    /// phrase is missing, as experimental Iraqi Arabic. Nothing is inserted.
    func translateClipboard(text: String, targetLanguageID: String) {
        let trimmed = TextUtilities.trimmed(text)
        guard !trimmed.isEmpty else {
            cancelActiveWork()
            state = .error(message: "The clipboard doesn't contain any text to translate.", badge: "UNAVAILABLE")
            return
        }
        guard trimmed.count <= TranslationLimits.maxCharacters else {
            cancelActiveWork()
            state = .error(
                message: "Copied text is longer than the \(TranslationLimits.maxCharacters)-character limit for one translation.",
                badge: "LIMITED · PHRASEBOOK"
            )
            return
        }

        startRequest { [weak self] gen in
            guard let self else { return }
            let detection = await self.manager.detectLanguage(for: trimmed)
            guard !Task.isCancelled, self.isCurrent(gen) else { return }

            let candidates: [String]
            if TextUtilities.containsArabicScript(trimmed) {
                if targetLanguageID == "ar" {
                    self.setError(
                        message: "The copied text looks like Arabic, which is already the target language. Change the target language to translate it.",
                        badge: "UNAVAILABLE",
                        generation: gen
                    )
                    return
                }
                candidates = targetLanguageID == "ar-IQ" ? ["ar"] : ["ar", "ar-IQ"]
            } else if let detectedID = detection?.languageID {
                let detectedName = TranslationLanguage.language(for: detectedID)?.englishName ?? detectedID
                if detectedID == targetLanguageID {
                    self.setError(
                        message: "The copied text looks like \(detectedName), which is already the target language. Change the target language to translate it.",
                        badge: "UNAVAILABLE",
                        generation: gen
                    )
                    return
                }
                if detectedID == "ar" {
                    self.setError(
                        message: "Couldn't confidently identify the copied text as English or Arabic. The offline phrasebook only covers English and Arabic.",
                        badge: "UNAVAILABLE",
                        generation: gen
                    )
                    return
                }
                guard TranslationLanguage.phrasebookLanguageIDs.contains(detectedID) else {
                    self.setError(
                        message: "This looks like \(detectedName). The keyboard's offline phrasebook only covers English, Modern Standard Arabic, and experimental Iraqi Arabic.",
                        badge: "LIMITED · PHRASEBOOK",
                        generation: gen
                    )
                    return
                }
                candidates = [detectedID]
            } else {
                self.setError(
                    message: "Couldn't identify the language as English or Arabic. The offline phrasebook only covers English and Arabic.",
                    badge: "UNAVAILABLE",
                    generation: gen
                )
                return
            }

            var lastError: Error = TranslationError.phraseNotFound
            for candidate in candidates {
                if candidate == targetLanguageID { continue }
                guard !Task.isCancelled, self.isCurrent(gen) else { return }
                let request = TranslationRequest(
                    text: trimmed,
                    sourceLanguageID: candidate,
                    targetLanguageID: targetLanguageID,
                    style: .natural,
                    preferredEngineID: OfflinePhrasebookEngine.engineID
                )
                do {
                    let result = try await self.manager.translate(request)
                    guard !Task.isCancelled, self.isCurrent(gen) else { return }
                    self.state = .result(result, replaceableSource: nil)
                    return
                } catch let error as TranslationError where error == .phraseNotFound {
                    lastError = error
                    continue
                } catch {
                    self.finish(error: error, generation: gen)
                    return
                }
            }
            self.finish(error: lastError, generation: gen)
        }
    }

    // MARK: Explicit error state

    /// Shows a local validation/error message (for example, Full Access is off
    /// for a clipboard action) and supersedes any in-flight request.
    func showError(message: String, badge: String) {
        cancelActiveWork()
        state = .error(message: message, badge: badge)
    }

    // MARK: Cancellation

    func cancel() {
        cancelActiveWork()
        if state != .idle {
            state = .idle
        }
    }

    private func cancelActiveWork() {
        generation += 1
        activeTask?.cancel()
        activeTask = nil
        let manager = self.manager
        Task { await manager.cancelCurrent() }
    }

    // MARK: Request plumbing

    private func startRequest(_ operation: @escaping @MainActor (Int) async -> Void) {
        generation += 1
        let gen = generation
        activeTask?.cancel()
        activeTask = nil
        state = .loading
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await operation(gen)
            if self.generation == gen {
                self.activeTask = nil
            }
        }
        activeTask = task
    }

    private func isCurrent(_ gen: Int) -> Bool {
        generation == gen
    }

    private func setError(message: String, badge: String, generation gen: Int) {
        guard !Task.isCancelled, isCurrent(gen) else { return }
        state = .error(message: message, badge: badge)
    }

    private func finish(error: Error, generation gen: Int) {
        guard !Task.isCancelled, isCurrent(gen) else { return }
        if error is CancellationError {
            if state == .loading { state = .idle }
            return
        }
        if let translationError = error as? TranslationError {
            if translationError == .cancelled || translationError == .stale {
                if state == .loading { state = .idle }
                return
            }
            let presentation = Self.presentation(for: translationError)
            state = .error(message: presentation.message, badge: presentation.badge)
        } else {
            state = .error(message: error.localizedDescription, badge: "UNAVAILABLE")
        }
    }

    private static func presentation(for error: TranslationError) -> (message: String, badge: String) {
        switch error {
        case .phraseNotFound:
            return (
                "This phrase isn't in the offline phrasebook. The keyboard only translates exact curated phrases — never free-form sentences.",
                "LIMITED · PHRASEBOOK"
            )
        case .unsupportedLanguagePair:
            return (
                "The offline phrasebook doesn't cover this language pair. It only translates English, Modern Standard Arabic, and experimental Iraqi Arabic.",
                "LIMITED · PHRASEBOOK"
            )
        case .sameLanguage:
            return (
                "The source and target languages are the same. Choose a different source or target language.",
                "UNAVAILABLE"
            )
        case .clipboardUnavailable:
            return (
                "Clipboard access isn't available. Full Access is needed for clipboard features; you can still type and use the phrasebook.",
                "FULL ACCESS NEEDED"
            )
        case .textTooLong(let maxCharacters):
            return (
                "Text is longer than the \(maxCharacters)-character limit for one translation.",
                "LIMITED · PHRASEBOOK"
            )
        case .emptyText:
            return ("There's no text before the cursor to translate. Type a phrase first.", "UNAVAILABLE")
        case .styleUnsupported(let style, let engineName):
            return (
                "\(style.displayName) tone isn't available from \(engineName). The keyboard uses the Natural tone only.",
                "UNAVAILABLE"
            )
        case .engineUnavailable(_, let reason), .engineFailed(let reason),
             .systemTranslationUnavailable(let reason), .downloadFailed(let reason):
            return (reason, "UNAVAILABLE")
        case .languageNotDetected:
            return ("Couldn't detect the language reliably. Select the source language manually.", "UNAVAILABLE")
        case .timedOut:
            return ("Translation took too long and was stopped.", "UNAVAILABLE")
        case .cancelled, .stale:
            return ("Translation was cancelled.", "UNAVAILABLE")
        case .noEngineAvailable:
            return (
                "No translation engine is available for this pair in the keyboard. The keyboard only uses its bundled offline phrasebook.",
                "UNAVAILABLE"
            )
        case .noKeyboardEngine, .systemSessionRequired:
            return (
                "That engine isn't available inside the keyboard. The keyboard only uses its bundled offline phrasebook.",
                "UNAVAILABLE"
            )
        }
    }
}
