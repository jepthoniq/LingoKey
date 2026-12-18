import UIKit

private let keyboardClipboardSuggestionsKey = "lingokey.keyboard.clipboardSuggestions"

/// Custom keyboard extension controller.
///
/// Main-thread typing path: key taps only call `UITextDocumentProxy`, toggle
/// cheap state, and (when a layout actually changes) rebuild the key rows.
/// Translation, language detection, and phrasebook loading happen inside
/// `TranslationManager` and its engines off the main thread. Nothing is
/// translated, inserted, or read from the clipboard without an explicit user
/// action, except the opt-in clipboard suggestion check on activation.
final class KeyboardViewController: UIInputViewController, KeyboardToolbarViewDelegate {
    private let keyboardView = KeyboardView()
    private let preferences = SharedPreferences.shared
    private let historyWriter = KeyboardHistoryWriter()
    private lazy var translationController: KeyboardTranslationController = {
        let registry = EngineRegistry(engines: [OfflinePhrasebookEngine()])
        let detector = NaturalLanguageDetector()
        let manager = TranslationManager(registry: registry, detector: detector)
        return KeyboardTranslationController(manager: manager)
    }()

    /// Local clipboard-suggestion preference used only when the App Group is
    /// unavailable (for example a free-account sideload with no App Groups).
    /// The app's shared setting wins whenever the shared container exists.
    private var localClipboardSuggestions = UserDefaults.standard.bool(
        forKey: keyboardClipboardSuggestionsKey
    )

    private var clipboardSuggestionsEnabled: Bool {
        AppStorageLocation.isUsingSharedContainer()
            ? settings.clipboardSuggestionsEnabled
            : localClipboardSuggestions
    }

    private let keyHaptic = UIImpactFeedbackGenerator(style: .light)
    private let actionHaptic = UIImpactFeedbackGenerator(style: .medium)
    private let selectionHaptic = UISelectionFeedbackGenerator()

    private var settings = SharedSettings()
    private var hasLoadedInitialState = false

    private var keyboardLanguage: KeyboardLanguage = .english
    private var page: KeyboardPage = .letters
    private var shiftState = ShiftStateMachine()
    private var sourceLanguageID = "en"
    private var targetLanguageID = "ar"

    private var heightConstraint: NSLayoutConstraint?
    private var lastNeedsGlobe: Bool?
    private var panelState: KeyboardPanelState = .hidden

    private var pendingSuggestionText: String?
    private var lastHandledClipboardFingerprint: String?
    private var clipboardCheckTask: Task<Void, Never>?
    private var clipboardCheckGeneration = 0
    private var isKeyboardVisible = false

    /// When the user taps Translate, the successful result replaces the source
    /// text immediately; the panel then offers Undo.
    private var pendingAutoReplace = false
    private var lastReplacement: (source: String, translated: String)?

    private var backspaceDelayTimer: Timer?
    private var backspaceRepeatTimer: Timer?
    private var backspaceDeletedOnPress = false

    // MARK: Lifecycle

    override func loadView() {
        view = keyboardView
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        keyboardView.toolbarView.delegate = self
        keyboardView.toolbarView.onClipboardLongPress = { [weak self] in
            self?.showClipboardOptions()
        }
        keyboardView.onKeyTap = { [weak self] spec, button in
            self?.handleKeyTap(spec, button: button)
        }
        keyboardView.onBackspacePress = { [weak self] pressed in
            self?.setBackspacePressed(pressed)
        }
        keyboardView.onAlternateCommitted = { [weak self] character in
            self?.insertAlternate(character)
        }
        keyboardView.contentHeightDidChange = { [weak self] in
            self?.updateHeightConstraint()
        }

        keyboardView.bannerView.onTranslate = { [weak self] in
            self?.acceptClipboardSuggestion()
        }
        keyboardView.bannerView.onDismiss = { [weak self] in
            self?.dismissClipboardSuggestion()
        }

        keyboardView.panelView.onInsert = { [weak self] in self?.insertResult() }
        keyboardView.panelView.onCopy = { [weak self] in self?.copyResult() }
        keyboardView.panelView.onReplace = { [weak self] in self?.replaceWithResult() }
        keyboardView.panelView.onDismiss = { [weak self] in self?.cancelTranslation() }
        keyboardView.panelView.onCancel = { [weak self] in self?.cancelTranslation() }
        keyboardView.panelView.onUndo = { [weak self] in self?.undoReplacement() }

        translationController.onStateChange = { [weak self] state in
            self?.translationStateChanged(state)
        }

        let initialHeight = KeyboardMetrics.totalHeight(
            width: 390,
            bottomInset: 0,
            showsBanner: false,
            showsPanel: false
        )
        let constraint = view.heightAnchor.constraint(equalToConstant: initialHeight)
        constraint.isActive = true
        heightConstraint = constraint

        refreshToolbar()
        reloadKeyboardLayout()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isKeyboardVisible = true
        reloadSettings()
        if !hasLoadedInitialState {
            hasLoadedInitialState = true
            initializeLanguagePairFromSettings()
            refreshToolbar()
        }
        reloadKeyboardLayout()
        updateHeightConstraint()
        prepareHapticsIfEnabled()
        updateClipboardObservation()
        checkClipboardOnActivation()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isKeyboardVisible = false
        NotificationCenter.default.removeObserver(self, name: UIPasteboard.changedNotification, object: nil)
        cancelClipboardCheck()
        pendingSuggestionText = nil
        keyboardView.setBannerVisible(false)
        stopBackspaceRepeat()
        translationController.cancel()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if lastNeedsGlobe != needsInputModeSwitchKey {
            reloadKeyboardLayout()
        }
        updateHeightConstraint()
    }

    deinit {
        backspaceDelayTimer?.invalidate()
        backspaceRepeatTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: Settings and initial state

    private func reloadSettings() {
        settings = preferences.settings
    }

    private func initializeLanguagePairFromSettings() {
        let allowed = TranslationLanguage.phrasebookLanguageIDs
        var target = allowed.contains(settings.targetLanguageID) ? settings.targetLanguageID : "ar"
        var source: String

        if settings.autoDetectSource {
            // The compact keyboard toolbar has no auto-detect option. Pick the
            // opposite phrasebook language so the first tap does something
            // useful; the user can change either side explicitly.
            source = target == "en" ? "ar" : "en"
        } else {
            source = allowed.contains(settings.sourceLanguageID) ? settings.sourceLanguageID : "en"
        }

        if source == target {
            switch target {
            case "en":
                source = "ar"
            case "ar", "ar-IQ":
                source = "en"
            default:
                target = "ar"
                source = "en"
            }
        }
        sourceLanguageID = source
        targetLanguageID = target
    }

    private func refreshToolbar() {
        keyboardView.toolbarView.update(sourceID: sourceLanguageID, targetID: targetLanguageID)
    }

    private func updateHeightConstraint() {
        guard let heightConstraint else { return }
        let width = view.bounds.width > 0 ? view.bounds.width : 390
        let height = KeyboardMetrics.totalHeight(
            width: width,
            bottomInset: view.safeAreaInsets.bottom,
            showsBanner: keyboardView.showsBanner,
            showsPanel: keyboardView.showsPanel
        )
        if abs(heightConstraint.constant - height) > 0.5 {
            heightConstraint.constant = height
        }
    }

    // MARK: KeyboardToolbarViewDelegate

    func toolbarDidSelectSource(_ languageID: String) {
        guard TranslationLanguage.phrasebookLanguageIDs.contains(languageID) else { return }
        if languageID == targetLanguageID {
            targetLanguageID = sourceLanguageID
        }
        sourceLanguageID = languageID
        languagePairDidChange()
    }

    func toolbarDidSelectTarget(_ languageID: String) {
        guard TranslationLanguage.phrasebookLanguageIDs.contains(languageID) else { return }
        if languageID == sourceLanguageID {
            sourceLanguageID = targetLanguageID
        }
        targetLanguageID = languageID
        languagePairDidChange()
    }

    func toolbarDidTapSwap() {
        let oldSource = sourceLanguageID
        sourceLanguageID = targetLanguageID
        targetLanguageID = oldSource
        languagePairDidChange()
    }

    func toolbarDidTapTranslate() {
        cancelClipboardCheck()
        hideBanner()
        playActionHaptic()

        guard sourceLanguageID != targetLanguageID else {
            translationController.showError(
                message: "لغة المصدر ولغة الهدف متطابقتان. اختر لغة مصدر أو هدفًا مختلفة.",
                badge: "غير متاح"
            )
            return
        }
        guard let source = KeyboardTextExtractor.extractSource(
            beforeContext: textDocumentProxy.documentContextBeforeInput
        ) else {
            translationController.showError(
                message: "لا يوجد نص قبل المؤشر لترجمته. اكتب عبارة أولًا.",
                badge: "غير متاح"
            )
            return
        }
        pendingAutoReplace = true
        translationController.translateTyped(
            text: source,
            sourceLanguageID: sourceLanguageID,
            targetLanguageID: targetLanguageID
        )
    }

    func toolbarDidTapClipboard() {
        pendingAutoReplace = false
        cancelClipboardCheck()
        hideBanner()
        playActionHaptic()

        guard hasFullAccess else {
            translationController.showError(
                message: "الوصول إلى الحافظة غير متاح. فعّل «السماح بالوصول الكامل» لـ LingoKey من الإعدادات لقراءة الحافظة، أو اكتب نصًا واضغط «ترجمة».",
                badge: "الوصول الكامل مطلوب"
            )
            return
        }
        guard UIPasteboard.general.hasStrings,
              let clipboardText = UIPasteboard.general.string,
              !clipboardText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            translationController.showError(
                message: "لا تحتوي الحافظة على نص لترجمته.",
                badge: "غير متاح"
            )
            return
        }
        translationController.translateClipboard(text: clipboardText, targetLanguageID: targetLanguageID)
    }

    func toolbarDidTapDismiss() {
        cancelClipboardCheck()
        hideBanner()
        translationController.cancel()
        stopBackspaceRepeat()
        dismissKeyboard()
    }

    private func languagePairDidChange() {
        pendingAutoReplace = false
        refreshToolbar()
        cancelClipboardCheck()
        hideBanner()
        translationController.cancel()
        playSelectionHaptic()
    }

    // MARK: Typing path

    private func handleKeyTap(_ spec: KeySpec, button: KeyboardKeyButton) {
        switch spec.kind {
        case .character(let value):
            insertCharacter(value)
        case .space:
            dismissPanelForTextChange()
            textDocumentProxy.insertText(" ")
            playKeyHaptic()
        case .returnKey:
            dismissPanelForTextChange()
            textDocumentProxy.insertText("\n")
            playKeyHaptic()
        case .backspace:
            break // Driven by touch-down/touch-up for repeat behavior.
        case .shift:
            handleShift()
        case .modeSwitch:
            page = KeyboardLayoutProvider.nextPage(after: page, language: keyboardLanguage)
            playSelectionHaptic()
            reloadKeyboardLayout()
        case .layoutSwitch:
            switchKeyboardLanguage()
        case .diacritics:
            toggleArabicDiacritics()
        case .globe:
            if let event = button.lastTouchEvent {
                handleInputModeList(from: button, with: event)
            } else {
                advanceToNextInputMode()
            }
        }
    }

    private func insertCharacter(_ value: String) {
        dismissPanelForTextChange()
        let inserted: String
        if keyboardLanguage == .english && page == .letters && shiftState.isUppercase {
            inserted = value.uppercased()
        } else {
            inserted = value
        }
        textDocumentProxy.insertText(inserted)

        if keyboardLanguage == .english && page == .letters && shiftState.state == .oneShot {
            shiftState.consumeLetter()
            reloadKeyboardLayout()
        }
        playKeyHaptic()
    }

    private func insertAlternate(_ value: String) {
        dismissPanelForTextChange()
        textDocumentProxy.insertText(value)
        playKeyHaptic()
    }

    private func handleShift() {
        playSelectionHaptic()
        if keyboardLanguage == .arabic {
            guard page == .letters || page == .arabicDiacritics else { return }
            page = page == .letters ? .arabicDiacritics : .letters
            reloadKeyboardLayout()
            return
        }
        guard keyboardLanguage == .english, page == .letters else { return }
        shiftState.tapShift(at: CACurrentMediaTime())
        reloadKeyboardLayout()
    }

    private func switchKeyboardLanguage() {
        keyboardLanguage = keyboardLanguage.other
        page = .letters
        shiftState.reset()
        playSelectionHaptic()
        reloadKeyboardLayout()
    }

    private func toggleArabicDiacritics() {
        guard keyboardLanguage == .arabic else { return }
        page = page == .arabicDiacritics ? .letters : .arabicDiacritics
        playSelectionHaptic()
        reloadKeyboardLayout()
    }

    private func reloadKeyboardLayout() {
        let needsGlobe = needsInputModeSwitchKey
        lastNeedsGlobe = needsGlobe
        let shifted = keyboardLanguage == .english && page == .letters && shiftState.isUppercase
        let layout = KeyboardLayoutProvider.layout(
            language: keyboardLanguage,
            page: page,
            needsGlobe: needsGlobe,
            shifted: shifted
        )
        keyboardView.render(layout: layout, shiftState: shiftState.state)
    }

    // MARK: Backspace repeat

    private func setBackspacePressed(_ pressed: Bool) {
        if pressed {
            backspaceDeletedOnPress = false
            dismissPanelForTextChange()
            textDocumentProxy.deleteBackward()
            backspaceDeletedOnPress = true
            playKeyHaptic()
            scheduleBackspaceDelay()
        } else {
            let shouldDeleteOnce = !backspaceDeletedOnPress
            backspaceDeletedOnPress = false
            stopBackspaceRepeat()
            if shouldDeleteOnce {
                // Accessibility activation can trigger touch-up without a
                // touch-down; still honor the press exactly once.
                dismissPanelForTextChange()
                textDocumentProxy.deleteBackward()
            }
        }
    }

    private func scheduleBackspaceDelay() {
        stopBackspaceRepeat()
        // Block-based timers with weak captures: the run loop must not retain
        // the controller, otherwise the extension could never be deallocated
        // while a repeat timer is armed.
        let timer = Timer(timeInterval: 0.45, repeats: false) { [weak self] _ in
            self?.backspaceDelayFired()
        }
        backspaceDelayTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func backspaceDelayFired() {
        backspaceDelayTimer = nil
        guard backspaceDeletedOnPress else { return }
        let timer = Timer(timeInterval: 0.09, repeats: true) { [weak self] _ in
            self?.backspaceRepeatFired()
        }
        backspaceRepeatTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func backspaceRepeatFired() {
        guard backspaceDeletedOnPress else {
            stopBackspaceRepeat()
            return
        }
        textDocumentProxy.deleteBackward()
    }

    private func stopBackspaceRepeat() {
        backspaceDelayTimer?.invalidate()
        backspaceDelayTimer = nil
        backspaceRepeatTimer?.invalidate()
        backspaceRepeatTimer = nil
    }

    // MARK: Translation panel

    private func translationStateChanged(_ state: KeyboardTranslationController.State) {
        let newPanelState: KeyboardPanelState
        switch state {
        case .idle:
            pendingAutoReplace = false
            lastReplacement = nil
            newPanelState = .hidden
        case .loading:
            newPanelState = .loading
        case .result(let result, let replaceableSource):
            let autoReplaceSource = pendingAutoReplace
                ? verifiedReplaceableSource(
                    replaceableSource,
                    for: result,
                    maxCharacters: TranslationLimits.maxKeyboardContextCharacters
                )
                : nil
            pendingAutoReplace = false
            if let source = autoReplaceSource, autoReplace(result: result, source: source) {
                newPanelState = .replaced(result)
            } else {
                newPanelState = .result(
                    result,
                    replaceableSource: verifiedReplaceableSource(replaceableSource, for: result)
                )
            }
        case .error(let message, let badge):
            pendingAutoReplace = false
            newPanelState = .error(message: message, badge: badge)
        }
        panelState = newPanelState
        keyboardView.setPanelState(newPanelState)
    }

    private func verifiedReplaceableSource(
        _ candidate: String?,
        for result: TranslationResult,
        maxCharacters: Int = TranslationLimits.maxReplaceCharacters
    ) -> String? {
        guard let candidate,
              candidate.count <= maxCharacters,
              candidate == result.sourceText,
              let current = KeyboardTextExtractor.extractSource(
                beforeContext: textDocumentProxy.documentContextBeforeInput
              ),
              current == candidate else {
            return nil
        }
        return candidate
    }

    /// Deletes the verified source before the cursor and inserts the
    /// translation. Returns false without changing anything when the text no
    /// longer matches.
    @discardableResult
    private func autoReplace(result: TranslationResult, source: String) -> Bool {
        guard let context = textDocumentProxy.documentContextBeforeInput,
              let deleteCount = KeyboardTextExtractor.replacementDeleteCount(
                beforeContext: context,
                source: source
              ) else {
            return false
        }
        for _ in 0..<deleteCount {
            textDocumentProxy.deleteBackward()
        }
        textDocumentProxy.insertText(result.translatedText)
        saveHistoryIfAllowed(result)
        lastReplacement = (source: source, translated: result.translatedText)
        playActionHaptic()
        return true
    }

    private func undoReplacement() {
        guard let last = lastReplacement,
              let context = textDocumentProxy.documentContextBeforeInput,
              let deleteCount = KeyboardTextExtractor.replacementDeleteCount(
                beforeContext: context,
                source: last.translated
              ) else {
            lastReplacement = nil
            translationController.cancel()
            return
        }
        for _ in 0..<deleteCount {
            textDocumentProxy.deleteBackward()
        }
        textDocumentProxy.insertText(last.source)
        lastReplacement = nil
        playSelectionHaptic()
        translationController.cancel()
    }

    private var currentResult: (result: TranslationResult, replaceableSource: String?)? {
        switch panelState {
        case .result(let result, let replaceableSource):
            return (result, replaceableSource)
        case .replaced(let result):
            return (result, nil)
        default:
            return nil
        }
    }

    private func dismissPanelForTextChange() {
        pendingAutoReplace = false
        guard panelState != .hidden else { return }
        translationController.cancel()
    }

    private func cancelTranslation() {
        pendingAutoReplace = false
        translationController.cancel()
        playSelectionHaptic()
    }

    private func insertResult() {
        guard let current = currentResult else { return }
        textDocumentProxy.insertText(current.result.translatedText)
        saveHistoryIfAllowed(current.result)
        playActionHaptic()
        translationController.cancel()
    }

    private func copyResult() {
        guard let current = currentResult else { return }
        guard hasFullAccess else {
            translationController.showError(
                message: "النسخ يحتاج الوصول الكامل. يمكنك بدلًا من ذلك الضغط على «إدراج» لإضافة الترجمة إلى نصك.",
                badge: "الوصول الكامل مطلوب"
            )
            return
        }
        UIPasteboard.general.string = current.result.translatedText
        if !isShowingReplacedResult {
            saveHistoryIfAllowed(current.result)
        }
        keyboardView.panelView.showCopiedConfirmation()
        playActionHaptic()
    }

    private var isShowingReplacedResult: Bool {
        if case .replaced = panelState { return true }
        return false
    }

    private func replaceWithResult() {
        guard let current = currentResult, let source = current.replaceableSource else { return }
        guard source == current.result.sourceText,
              let context = textDocumentProxy.documentContextBeforeInput,
              let deleteCount = KeyboardTextExtractor.replacementDeleteCount(
                beforeContext: context,
                source: source
              ) else {
            translationController.showError(
                message: "تغيّر النص قبل المؤشر، لذا أُلغي الاستبدال. لم يتغير شيء. اضغط «ترجمة» مرة أخرى للمحاولة.",
                badge: "غير متاح"
            )
            return
        }

        for _ in 0..<deleteCount {
            textDocumentProxy.deleteBackward()
        }
        textDocumentProxy.insertText(current.result.translatedText)
        playActionHaptic()
        translationController.cancel()
    }

    private func saveHistoryIfAllowed(_ result: TranslationResult) {
        let latest = preferences.settings
        settings.historyEnabled = latest.historyEnabled
        guard latest.historyEnabled, hasFullAccess else { return }
        historyWriter.record(result: result)
    }

    // MARK: Clipboard suggestion (opt-in, activation-time only)

    private func showClipboardOptions() {
        playSelectionHaptic()
        let usesSharedSettings = AppStorageLocation.isUsingSharedContainer()
        let enabled = clipboardSuggestionsEnabled
        let message: String
        if usesSharedSettings {
            message = enabled
                ? "اقتراحات الحافظة مفعّلة. يمكنك إيقافها من تطبيق LingoKey."
                : "اقتراحات الحافظة متوقفة. يمكنك تفعيلها من تطبيق LingoKey."
        } else {
            message = enabled
                ? "اقتراح ترجمة النص المنسوخ مفعّل. سيظهر الاقتراح عند تفعيل لوحة المفاتيح إذا كانت الحافظة تحتوي نصًا جديدًا."
                : "اقتراح ترجمة النص المنسوخ متوقف. فعّله ليظهر اقتراح عند تفعيل لوحة المفاتيح إذا كانت الحافظة تحتوي نصًا جديدًا."
        }
        let alert = UIAlertController(title: "الحافظة", message: message, preferredStyle: .alert)
        if !usesSharedSettings {
            alert.addAction(UIAlertAction(title: enabled ? "إيقاف الاقتراح" : "تشغيل الاقتراح", style: .default) { [weak self] _ in
                guard let self else { return }
                self.localClipboardSuggestions = !enabled
                UserDefaults.standard.set(self.localClipboardSuggestions, forKey: keyboardClipboardSuggestionsKey)
                if self.localClipboardSuggestions {
                    self.updateClipboardObservation()
                    self.checkClipboardOnActivation()
                } else {
                    self.updateClipboardObservation()
                    self.hideBanner()
                }
            })
        }
        alert.addAction(UIAlertAction(title: "إغلاق", style: .cancel))
        present(alert, animated: true)
    }

    private func checkClipboardOnActivation() {        cancelClipboardCheck()
        hideBanner()

        guard clipboardSuggestionsEnabled, hasFullAccess else { return }
        guard UIPasteboard.general.hasStrings,
              let clipboardText = UIPasteboard.general.string else {
            return
        }
        let trimmed = TextUtilities.trimmed(clipboardText)
        guard !trimmed.isEmpty else { return }

        let fingerprint = LocalFingerprint.fingerprint(trimmed)
        let target = targetLanguageID
        let generation = clipboardCheckGeneration

        clipboardCheckTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let detection = await self.translationController.detectLanguage(for: trimmed)
            guard !Task.isCancelled,
                  self.isKeyboardVisible,
                  self.clipboardCheckGeneration == generation,
                  self.panelState == .hidden else {
                return
            }

            let detectedID = detection?.languageID
            let pairSupported: Bool = {
                guard let detectedID,
                      TranslationLanguage.phrasebookLanguageIDs.contains(detectedID),
                      TranslationLanguage.phrasebookLanguageIDs.contains(target) else {
                    return false
                }
                return detectedID != target
            }()

            let decision = ClipboardSuggestionPolicy().evaluate(
                text: trimmed,
                targetLanguageID: target,
                detectedLanguageID: detectedID,
                isPairSupported: pairSupported,
                fingerprint: fingerprint,
                lastHandledFingerprint: self.lastHandledClipboardFingerprint
            )
            switch decision {
            case .suggest:
                self.lastHandledClipboardFingerprint = fingerprint
                self.pendingSuggestionText = trimmed
                self.keyboardView.setBannerVisible(true)
            case .ignore:
                self.keyboardView.setBannerVisible(false)
            }
        }
    }

    private func cancelClipboardCheck() {
        clipboardCheckGeneration += 1
        clipboardCheckTask?.cancel()
        clipboardCheckTask = nil
    }

    /// Registers for pasteboard changes only while the keyboard is visible and
    /// the user opted in with Full Access. iOS does not guarantee cross-process
    /// pasteboard notifications, so activation still performs a fresh check.
    private func updateClipboardObservation() {
        NotificationCenter.default.removeObserver(self, name: UIPasteboard.changedNotification, object: nil)
        guard clipboardSuggestionsEnabled, hasFullAccess else { return }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(clipboardDidChange),
            name: UIPasteboard.changedNotification,
            object: nil
        )
    }

    @objc private func clipboardDidChange() {
        guard isKeyboardVisible, panelState == .hidden else { return }
        checkClipboardOnActivation()
    }

    private func hideBanner() {
        pendingSuggestionText = nil
        keyboardView.setBannerVisible(false)
    }

    private func acceptClipboardSuggestion() {
        pendingAutoReplace = false
        guard let text = pendingSuggestionText, hasFullAccess else {
            dismissClipboardSuggestion()
            return
        }
        hideBanner()
        playActionHaptic()
        translationController.translateClipboard(text: text, targetLanguageID: targetLanguageID)
    }

    private func dismissClipboardSuggestion() {
        hideBanner()
        playSelectionHaptic()
    }

    // MARK: Haptics

    private func prepareHapticsIfEnabled() {
        guard settings.hapticsEnabled else { return }
        keyHaptic.prepare()
        actionHaptic.prepare()
        selectionHaptic.prepare()
    }

    private func playKeyHaptic() {
        guard settings.hapticsEnabled else { return }
        keyHaptic.impactOccurred(intensity: 0.65)
    }

    private func playActionHaptic() {
        guard settings.hapticsEnabled else { return }
        actionHaptic.impactOccurred(intensity: 0.8)
    }

    private func playSelectionHaptic() {
        guard settings.hapticsEnabled else { return }
        selectionHaptic.selectionChanged()
    }
}

// MARK: - History writer
/// Lazily opens the shared library on a utility queue so neither the keyboard
/// main thread nor translation results wait on disk I/O. Only Insert and Copy
/// call this, and only when history is enabled and Full Access is allowed.
private final class KeyboardHistoryWriter: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.lingokey.keyboard.history", qos: .utility)
    private var library: TranslationLibrary?

    func record(result: TranslationResult) {
        queue.async { [self] in
            if library == nil {
                library = TranslationLibrary(fileURL: AppStorageLocation.libraryFileURL())
            }
            library?.recordHistory(from: result, historyEnabled: true)
        }
    }
}
