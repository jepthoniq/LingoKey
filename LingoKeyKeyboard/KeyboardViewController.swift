import UIKit

private enum KeyboardLocalKey {
    static let layoutLanguage = "lingokey.keyboard.layoutLanguage"
    /// Pasteboard change counter that was already handled automatically, so
    /// reopening the keyboard does not translate the same clipboard again.
    static let autoHandledClipboardChangeCount = "lingokey.keyboard.autoHandledClipboardChangeCount"
}

private extension KeyboardAppearanceMode {
    /// UIKit style applied to the whole keyboard extension.
    var userInterfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Custom keyboard extension controller.
///
/// Main-thread typing path: key taps only call `UITextDocumentProxy`, toggle
/// cheap state, and (when a layout actually changes) rebuild the key rows.
/// Translation, language detection, and phrasebook/Google loading happen inside
/// `TranslationManager` and its engines off the main thread. With Full Access,
/// each clipboard change is translated automatically at most once (tracked by
/// a persisted handled `changeCount`); tapping the translation key shows the
/// cached bubble or translates the current clipboard on demand.
final class KeyboardViewController: UIInputViewController, KeyboardToolbarViewDelegate {
    private let keyboardView = KeyboardView()
    private let preferences = SharedPreferences.shared
    private let historyWriter = KeyboardHistoryWriter()
    private lazy var translationController: KeyboardTranslationController = {
        let registry = EngineRegistry(engines: [GoogleTranslationEngine(), LingvaTranslationEngine(), OfflinePhrasebookEngine()])
        let detector = NaturalLanguageDetector()
        let manager = TranslationManager(registry: registry, detector: detector)
        return KeyboardTranslationController(manager: manager)
    }()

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

    private var lastHandledClipboardFingerprint: String?
    private var autoHandledClipboardChangeCount: Int?
    private var clipboardCheckTask: Task<Void, Never>?
    private var clipboardCheckGeneration = 0
    private var clipboardPollTimer: Timer?
    private var lastObservedPasteboardChangeCount = 0
    private var cachedPasteboardChangeCount = -1
    private var cachedPasteboardText: String?
    private var isKeyboardVisible = false
    /// True while a clipboard translation should be displayed in the banner
    /// bubble instead of the result panel.
    private var clipboardResultInBubble = false

    /// When the user taps Translate, the successful result replaces the source
    /// text immediately and no extra result interface is shown.
    private var pendingAutoReplace = false

    private var backspaceDelayTimer: Timer?
    private var backspaceRepeatTimer: Timer?
    private var backspaceDeletedOnPress = false

    private var availableLanguageIDs: [String] {
        hasFullAccess
            ? TranslationLanguage.catalog.map(\.id)
            : TranslationLanguage.phrasebookLanguageIDs
    }

    private var preferredTranslationEngineID: String? {
        // With Full Access the registry can pick Google for normal pairs and
        // fall back to the phrasebook when it covers the pair. Without it there
        // is no network, so the phrasebook is forced.
        hasFullAccess ? nil : OfflinePhrasebookEngine.engineID
    }

    // MARK: Lifecycle

    override func loadView() {
        view = keyboardView
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        keyboardView.toolbarView.delegate = self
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

        keyboardView.panelView.onInsert = { [weak self] in self?.insertResult() }
        keyboardView.panelView.onCopy = { [weak self] in self?.copyResult() }
        keyboardView.panelView.onReplace = { [weak self] in self?.replaceWithResult() }
        keyboardView.panelView.onDismiss = { [weak self] in self?.cancelTranslation() }
        keyboardView.panelView.onCancel = { [weak self] in self?.cancelTranslation() }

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

        if let raw = UserDefaults.standard.string(forKey: KeyboardLocalKey.layoutLanguage),
           let saved = KeyboardLanguage(rawValue: raw) {
            keyboardLanguage = saved
        }
        autoHandledClipboardChangeCount = UserDefaults.standard.object(
            forKey: KeyboardLocalKey.autoHandledClipboardChangeCount
        ) as? Int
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
        startClipboardPollingIfAllowed()
        checkClipboardOnActivation()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isKeyboardVisible = false
        stopClipboardPolling()
        NotificationCenter.default.removeObserver(self, name: UIPasteboard.changedNotification, object: nil)
        cancelClipboardCheck()
        clipboardResultInBubble = false
        keyboardView.hideLanguagePicker()
        keyboardView.hideTranslationBubble()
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
        clipboardPollTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: Settings and initial state

    private func reloadSettings() {
        settings = preferences.settings
        applyAppearance()
    }

    private func applyAppearance() {
        view.overrideUserInterfaceStyle = settings.appearanceMode.userInterfaceStyle
        keyboardView.toolbarView.updateAppearance(settings.appearanceMode)
    }

    private func initializeLanguagePairFromSettings() {
        let allowed = availableLanguageIDs
        var target = allowed.contains(settings.targetLanguageID) ? settings.targetLanguageID : "ar"
        var source: String

        if settings.autoDetectSource {
            // The compact keyboard supports auto-detection as a source mode.
            source = "auto"
        } else {
            source = allowed.contains(settings.sourceLanguageID) ? settings.sourceLanguageID : "en"
        }

        if source == target {
            switch target {
            case "en":
                source = "ar"
            case "ar":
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
        keyboardView.toolbarView.update(
            sourceID: sourceLanguageID,
            targetID: targetLanguageID
        )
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

    func toolbarDidTapSource() {
        presentLanguagePicker()
    }

    func toolbarDidTapTarget() {
        presentLanguagePicker()
    }

    func toolbarDidTapSwap() {
        guard sourceLanguageID != "auto" else { return }
        applyLanguagePair(sourceID: targetLanguageID, targetID: sourceLanguageID)
    }

    func toolbarDidTapAppearance() {
        let modes = KeyboardAppearanceMode.allCases
        let index = modes.firstIndex(of: settings.appearanceMode) ?? 0
        let next = modes[(index + 1) % modes.count]
        settings.appearanceMode = next
        _ = preferences.update { $0.appearanceMode = next }
        applyAppearance()
        playSelectionHaptic()
    }

    private func presentLanguagePicker() {
        cancelClipboardCheck()
        clipboardResultInBubble = false
        pendingAutoReplace = false
        translationController.cancel()
        keyboardView.hideTranslationBubble()
        playSelectionHaptic()
        keyboardView.showLanguagePicker(
            sourceID: sourceLanguageID,
            targetID: targetLanguageID,
            availableLanguageIDs: availableLanguageIDs,
            onConfirm: { [weak self] sourceID, targetID in
                self?.languagePickerDidConfirm(sourceID: sourceID, targetID: targetID)
            },
            onInteraction: { [weak self] in
                self?.playSelectionHaptic()
            }
        )
    }

    private func languagePickerDidConfirm(sourceID: String, targetID: String) {
        keyboardView.hideLanguagePicker()
        applyLanguagePair(sourceID: sourceID, targetID: targetID)
    }

    private func applyLanguagePair(sourceID: String, targetID: String) {
        let allowed = availableLanguageIDs
        let resolvedSource: String
        if sourceID == "auto" {
            resolvedSource = "auto"
        } else if allowed.contains(sourceID) {
            resolvedSource = sourceID
        } else {
            resolvedSource = allowed.contains("en") ? "en" : (allowed.first ?? "en")
        }
        var resolvedTarget = allowed.contains(targetID)
            ? targetID
            : (allowed.contains("ar") ? "ar" : (allowed.first ?? "ar"))
        if resolvedSource != "auto", resolvedSource == resolvedTarget {
            resolvedTarget = allowed.first(where: { $0 != resolvedSource }) ?? resolvedTarget
        }
        guard resolvedSource != resolvedTarget else { return }

        let changed = resolvedSource != sourceLanguageID || resolvedTarget != targetLanguageID
        sourceLanguageID = resolvedSource
        targetLanguageID = resolvedTarget

        if changed {
            languagePairDidChange()
        } else {
            pendingAutoReplace = false
            refreshToolbar()
            playSelectionHaptic()
        }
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
            sourceLanguageID: sourceLanguageID == "auto" ? nil : sourceLanguageID,
            targetLanguageID: targetLanguageID,
            preferredEngineID: preferredTranslationEngineID
        )
    }

    private func languagePairDidChange() {
        pendingAutoReplace = false
        persistLanguagePair()
        refreshToolbar()
        cancelClipboardCheck()
        hideBanner()
        clearClipboardBubble()
        translationController.cancel()
        playSelectionHaptic()
    }

    /// The keyboard owns the pair it shows, so persist it. With an App Group
    /// this writes the shared settings (the app sees it too); without one it
    /// falls back to the extension's own defaults and survives a restart.
    private func persistLanguagePair() {
        preferences.update {
            if self.sourceLanguageID == "auto" {
                $0.autoDetectSource = true
            } else {
                $0.sourceLanguageID = self.sourceLanguageID
                $0.autoDetectSource = false
            }
            $0.targetLanguageID = self.targetLanguageID
        }
        settings = preferences.settings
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
        case .translationBubble:
            handleTranslationBubbleTap()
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
        UserDefaults.standard.set(
            keyboardLanguage.rawValue,
            forKey: KeyboardLocalKey.layoutLanguage
        )
        playSelectionHaptic()
        reloadKeyboardLayout()
    }

    private func toggleArabicDiacritics() {
        guard keyboardLanguage == .arabic else { return }
        page = page == .arabicDiacritics ? .letters : .arabicDiacritics
        playSelectionHaptic()
        reloadKeyboardLayout()
    }

    private func handleTranslationBubbleTap() {
        playSelectionHaptic()
        if keyboardView.isTranslationBubbleVisible {
            keyboardView.hideTranslationBubble()
        } else if keyboardView.hasTranslationBubbleContent {
            keyboardView.showExistingTranslationBubble()
        } else {
            checkClipboardForUserRequest()
        }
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
        if clipboardResultInBubble {
            switch state {
            case .loading:
                panelState = .hidden
                keyboardView.setPanelState(.hidden)
                keyboardView.setTranslationBubbleLoading(true)
                keyboardView.toolbarView.setTranslating(true)
                return
            case .result(let result, _):
                clipboardResultInBubble = false
                keyboardView.setTranslationBubbleLoading(false)
                keyboardView.toolbarView.setTranslating(false)
                showClipboardBubble(
                    text: result.translatedText,
                    footer: "\(languageName(result.sourceLanguageID)) ← \(languageName(result.targetLanguageID)) · \(result.engineName)"
                )
                translationController.cancel()
                return
            case .error(let message, _):
                clipboardResultInBubble = false
                keyboardView.setTranslationBubbleLoading(false)
                keyboardView.toolbarView.setTranslating(false)
                showClipboardBubble(text: message, footer: "تعذّرت الترجمة", isError: true)
                translationController.cancel()
                return
            case .idle:
                clipboardResultInBubble = false
                keyboardView.setTranslationBubbleLoading(false)
                keyboardView.toolbarView.setTranslating(false)
            }
        }

        let newPanelState: KeyboardPanelState
        switch state {
        case .idle:
            pendingAutoReplace = false
            keyboardView.toolbarView.setTranslating(false)
            newPanelState = .hidden
        case .loading:
            keyboardView.toolbarView.setTranslating(true)
            newPanelState = .loading
        case .result(let result, let replaceableSource):
            keyboardView.toolbarView.setTranslating(false)
            let autoReplaceSource = pendingAutoReplace
                ? verifiedReplaceableSource(
                    replaceableSource,
                    for: result,
                    maxCharacters: TranslationLimits.maxKeyboardContextCharacters
                )
                : nil
            pendingAutoReplace = false
            if let source = autoReplaceSource {
                autoReplace(result: result, source: source)
            }
            // No extra result interface: the text itself was replaced.
            newPanelState = .hidden
        case .error(let message, let badge):
            pendingAutoReplace = false
            keyboardView.toolbarView.setTranslating(false)
            newPanelState = .error(message: message, badge: badge)
        }
        panelState = newPanelState
        keyboardView.setPanelState(newPanelState)
    }

    private func languageName(_ languageID: String) -> String {
        TranslationLanguage.language(for: languageID)?.arabicName ?? languageID
    }

    private func showClipboardBubble(text: String, footer: String, isError: Bool = false) {
        keyboardView.showTranslationBubble(text: text, footer: footer, isError: isError)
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
        playActionHaptic()
        return true
    }

    private var currentResult: (result: TranslationResult, replaceableSource: String?)? {
        guard case .result(let result, let replaceableSource) = panelState else { return nil }
        return (result, replaceableSource)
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
        saveHistoryIfAllowed(current.result)
        keyboardView.panelView.showCopiedConfirmation()
        playActionHaptic()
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

    // MARK: Clipboard translation

    /// Automatic path: runs when the keyboard becomes visible or when iOS
    /// reports a pasteboard change while it is visible. Each pasteboard change
    /// is translated automatically at most once, even after closing/reopening
    /// the keyboard or relaunching the extension. Later requests are explicit:
    /// the translation key shows the cached bubble or translates on demand.
    private func checkClipboardOnActivation() {
        checkClipboard(userInitiated: false)
    }

    /// User tapped the translation key. Translates the current clipboard on
    /// demand even when its change was already handled automatically earlier.
    private func checkClipboardForUserRequest() {
        checkClipboard(userInitiated: true)
    }

    private func checkClipboard(userInitiated: Bool) {
        cancelClipboardCheck()
        let wasTranslatingClipboard = clipboardResultInBubble
        hideBanner()
        if wasTranslatingClipboard {
            translationController.cancel()
        }
        let changeCount = UIPasteboard.general.changeCount
        lastObservedPasteboardChangeCount = changeCount

        guard hasFullAccess, !keyboardView.isLanguagePickerVisible else { return }
        if !userInitiated, changeCount == autoHandledClipboardChangeCount {
            return
        }
        clearClipboardBubble()
        guard let clipboardText = readClipboardIfChanged() else {
            markClipboardChangeHandled(changeCount)
            return
        }
        let trimmed = TextUtilities.trimmed(clipboardText)
        guard !trimmed.isEmpty else {
            markClipboardChangeHandled(changeCount)
            return
        }

        let fingerprint = LocalFingerprint.fingerprint(trimmed)
        let primarySource = sourceLanguageID == "auto" ? nil : sourceLanguageID
        let primaryTarget = targetLanguageID
        let generation = clipboardCheckGeneration

        clipboardCheckTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let detection = await self.translationController.detectLanguage(for: trimmed)
            guard !Task.isCancelled,
                  self.isKeyboardVisible,
                  self.clipboardCheckGeneration == generation,
                  self.panelState == .hidden,
                  !self.keyboardView.isLanguagePickerVisible else {
                return
            }

            let detectedID = TextUtilities.containsArabicScript(trimmed)
                ? "ar"
                : detection?.languageID
            // Bidirectional: copied text in the current target language is
            // translated back into the current source language.
            let effectiveTarget: String = {
                guard let detectedID,
                      let primarySource,
                      detectedID == primaryTarget,
                      primarySource != primaryTarget else {
                    return primaryTarget
                }
                return primarySource
            }()
            let pairSupported: Bool = {
                guard let detectedID,
                      TranslationLanguage.language(for: detectedID) != nil,
                      TranslationLanguage.language(for: effectiveTarget) != nil else {
                    return false
                }
                return detectedID != effectiveTarget
            }()

            let decision = ClipboardSuggestionPolicy().evaluate(
                text: trimmed,
                targetLanguageID: effectiveTarget,
                detectedLanguageID: detectedID,
                isPairSupported: pairSupported,
                fingerprint: fingerprint,
                lastHandledFingerprint: userInitiated ? nil : self.lastHandledClipboardFingerprint
            )
            self.markClipboardChangeHandled(changeCount)
            switch decision {
            case .suggest:
                self.lastHandledClipboardFingerprint = fingerprint
                self.clipboardResultInBubble = true
                self.translationController.translateClipboard(
                    text: trimmed,
                    targetLanguageID: effectiveTarget,
                    preferredEngineID: self.preferredTranslationEngineID
                )
            case .ignore:
                self.keyboardView.hideTranslationBubble()
            }
        }
    }

    private func markClipboardChangeHandled(_ changeCount: Int) {
        guard autoHandledClipboardChangeCount != changeCount else { return }
        autoHandledClipboardChangeCount = changeCount
        UserDefaults.standard.set(
            changeCount,
            forKey: KeyboardLocalKey.autoHandledClipboardChangeCount
        )
    }

    private func clearClipboardBubble() {
        keyboardView.clearTranslationBubbleContent()
    }

    /// Reads the pasteboard at most once per change. Reusing the cached text
    /// avoids repeated iOS "Allow Paste" prompts for the same copied content.
    private func readClipboardIfChanged() -> String? {
        let count = UIPasteboard.general.changeCount
        if count == cachedPasteboardChangeCount {
            return cachedPasteboardText
        }
        guard UIPasteboard.general.hasStrings else {
            cachedPasteboardChangeCount = count
            cachedPasteboardText = nil
            return nil
        }
        let text = UIPasteboard.general.string
        cachedPasteboardChangeCount = count
        cachedPasteboardText = text
        return text
    }

    private func cancelClipboardCheck() {
        clipboardCheckGeneration += 1
        clipboardCheckTask?.cancel()
        clipboardCheckTask = nil
    }

    /// Registers for pasteboard changes while the keyboard is visible. iOS does
    /// not guarantee cross-process pasteboard notifications, so activation
    /// still performs a fresh check.
    private func updateClipboardObservation() {
        NotificationCenter.default.removeObserver(self, name: UIPasteboard.changedNotification, object: nil)
        guard hasFullAccess else { return }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(clipboardDidChange),
            name: UIPasteboard.changedNotification,
            object: nil
        )
    }

    @objc private func clipboardDidChange() {
        guard isKeyboardVisible, panelState == .hidden, !keyboardView.isLanguagePickerVisible else { return }
        checkClipboardOnActivation()
    }

    /// Watches only the pasteboard change counter while the keyboard is visible
    /// with Full Access. Content is read by `checkClipboardOnActivation` only
    /// after the counter changes.
    private func startClipboardPollingIfAllowed() {
        stopClipboardPolling()
        guard hasFullAccess else { return }
        lastObservedPasteboardChangeCount = UIPasteboard.general.changeCount
        let timer = Timer(timeInterval: 0.8, repeats: true) { [weak self] _ in
            self?.pasteboardPollFired()
        }
        clipboardPollTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopClipboardPolling() {
        clipboardPollTimer?.invalidate()
        clipboardPollTimer = nil
    }

    private func pasteboardPollFired() {
        let count = UIPasteboard.general.changeCount
        guard count != lastObservedPasteboardChangeCount else { return }
        lastObservedPasteboardChangeCount = count
        guard isKeyboardVisible, panelState == .hidden, !keyboardView.isLanguagePickerVisible else { return }
        checkClipboardOnActivation()
    }

    private func hideBanner() {
        clipboardResultInBubble = false
        keyboardView.hideTranslationBubble()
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
