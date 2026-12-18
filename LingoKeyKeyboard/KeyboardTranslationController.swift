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
    func translateTyped(
        text: String,
        sourceLanguageID: String,
        targetLanguageID: String,
        preferredEngineID: String?
    ) {
        // The source is passed through even when it is long: the host decides
        // whether to offer the manual Replace button (120-character limit) or
        // the automatic replace-with-undo flow.
        let replaceableSource: String? = text
        startRequest { [weak self] gen in
            guard let self else { return }
            let request = TranslationRequest(
                text: text,
                sourceLanguageID: sourceLanguageID,
                targetLanguageID: targetLanguageID,
                style: .natural,
                preferredEngineID: preferredEngineID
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
    func translateClipboard(text: String, targetLanguageID: String, preferredEngineID: String?) {
        let trimmed = TextUtilities.trimmed(text)
        guard !trimmed.isEmpty else {
            cancelActiveWork()
            state = .error(message: "لا تحتوي الحافظة على نص لترجمته.", badge: "غير متاح")
            return
        }
        guard trimmed.count <= TranslationLimits.maxCharacters else {
            cancelActiveWork()
            state = .error(
                message: "النص المنسوخ أطول من الحد المسموح (\(TranslationLimits.maxCharacters) حرفًا) لترجمة واحدة.",
                badge: "محدودة · كتاب العبارات"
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
                        message: "النص المنسوخ يبدو عربيًا، والعربية هي لغة الهدف بالفعل. غيّر لغة الهدف لترجمته.",
                        badge: "غير متاح",
                        generation: gen
                    )
                    return
                }
                candidates = targetLanguageID == "ar-IQ" ? ["ar"] : ["ar", "ar-IQ"]
            } else if let detectedID = detection?.languageID {
                let detectedName = TranslationLanguage.language(for: detectedID)?.arabicName ?? detectedID
                if detectedID == targetLanguageID {
                    self.setError(
                        message: "النص المنسوخ يبدو \(detectedName)، وهي لغة الهدف بالفعل. غيّر لغة الهدف لترجمته.",
                        badge: "غير متاح",
                        generation: gen
                    )
                    return
                }
                if detectedID == "ar" {
                    self.setError(
                        message: "تعذّر تحديد ما إذا كان النص المنسوخ إنجليزيًا أو عربيًا بثقة. يغطي كتاب العبارات دون اتصال الإنجليزية والعربية فقط.",
                        badge: "غير متاح",
                        generation: gen
                    )
                    return
                }
                guard TranslationLanguage.phrasebookLanguageIDs.contains(detectedID) else {
                    self.setError(
                        message: "يبدو أن هذا النص \(detectedName). يغطي كتاب العبارات دون اتصال في لوحة المفاتيح الإنجليزية والعربية الفصحى والعربية العراقية التجريبية فقط.",
                        badge: "محدودة · كتاب العبارات",
                        generation: gen
                    )
                    return
                }
                candidates = [detectedID]
            } else {
                self.setError(
                    message: "تعذّر تحديد اللغة على أنها إنجليزية أو عربية. يغطي كتاب العبارات دون اتصال الإنجليزية والعربية فقط.",
                    badge: "غير متاح",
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
                    preferredEngineID: preferredEngineID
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
            state = .error(message: error.localizedDescription, badge: "غير متاح")
        }
    }

    private static func presentation(for error: TranslationError) -> (message: String, badge: String) {
        switch error {
        case .phraseNotFound:
            return (
                "هذه العبارة غير موجودة في كتاب العبارات دون اتصال. تترجم لوحة المفاتيح العبارات المحددة المختارة فقط — ولا تترجم الجمل الحرة أبدًا.",
                "محدودة · كتاب العبارات"
            )
        case .unsupportedLanguagePair:
            return (
                "كتاب العبارات دون اتصال لا يغطي زوج اللغات هذا. يترجم الإنجليزية والعربية الفصحى والعربية العراقية التجريبية فقط.",
                "محدودة · كتاب العبارات"
            )
        case .sameLanguage:
            return (
                "لغة المصدر ولغة الهدف متطابقتان. اختر لغة مصدر أو هدفًا مختلفة.",
                "غير متاح"
            )
        case .clipboardUnavailable:
            return (
                "الوصول إلى الحافظة غير متاح. يلزم الوصول الكامل لميزات الحافظة؛ ما زالت الكتابة وكتاب العبارات متاحتين.",
                "الوصول الكامل مطلوب"
            )
        case .textTooLong(let maxCharacters):
            return (
                "النص أطول من الحد المسموح (\(maxCharacters) حرفًا) لترجمة واحدة.",
                "محدودة · كتاب العبارات"
            )
        case .emptyText:
            return ("لا يوجد نص قبل المؤشر لترجمته. اكتب عبارة أولًا.", "غير متاح")
        case .styleUnsupported(let style, let engineName):
            return (
                "نمط \(style.displayName) غير متاح من \(engineName). تستخدم لوحة المفاتيح النمط «طبيعي» فقط.",
                "غير متاح"
            )
        case .engineUnavailable(_, let reason), .engineFailed(let reason),
             .systemTranslationUnavailable(let reason), .downloadFailed(let reason):
            return (reason, "غير متاح")
        case .languageNotDetected:
            return ("تعذّر تحديد اللغة بثقة. اختر لغة المصدر يدويًا.", "غير متاح")
        case .timedOut:
            return ("استغرقت الترجمة وقتًا طويلًا وتم إيقافها.", "غير متاح")
        case .cancelled, .stale:
            return ("أُلغيت الترجمة.", "غير متاح")
        case .noEngineAvailable:
            return (
                "لا يوجد محرك ترجمة متاح لهذا الزوج في لوحة المفاتيح. تستخدم لوحة المفاتيح كتاب العبارات المضمّن دون اتصال فقط.",
                "غير متاح"
            )
        case .noKeyboardEngine, .systemSessionRequired:
            return (
                "هذا المحرك غير متاح داخل لوحة المفاتيح. تستخدم لوحة المفاتيح كتاب العبارات المضمّن دون اتصال فقط.",
                "غير متاح"
            )
        }
    }
}
