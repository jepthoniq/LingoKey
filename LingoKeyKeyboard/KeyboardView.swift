import UIKit

/// Root view of the keyboard extension: compact toolbar, optional clipboard
/// suggestion banner, optional translation panel, and four key rows rendered
/// from pure layout data. Ordinary key insertion never touches this view's
/// hierarchy; rows are only rebuilt when the layout, page, or shift state
/// actually changes.
final class KeyboardView: UIView {
    let toolbarView = KeyboardToolbarView()
    let bannerView = ClipboardSuggestionBannerView()
    let panelView = KeyboardResultPanelView()

    var onKeyTap: ((KeySpec, KeyboardKeyButton) -> Void)?
    var onBackspacePress: ((Bool) -> Void)?
    var onAlternateCommitted: ((String) -> Void)?
    var contentHeightDidChange: (() -> Void)?

    private let rowsContainer = UIStackView()
    private let alternatesPopup = KeyAlternatesPopupView()
    private let translationBubbleView = TranslationBubbleView()
    let languagePickerView = KeyboardLanguagePickerView()
    private weak var translationBubbleKey: KeyboardKeyButton?
    private var currentLanguage: KeyboardLanguage = .english
    private var bannerHeightConstraint: NSLayoutConstraint?
    private var panelHeightConstraint: NSLayoutConstraint?
    private(set) var showsBanner = false
    private(set) var showsPanel = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("KeyboardView is created in code")
    }

    private func setup() {
        backgroundColor = KeyboardTheme.background

        toolbarView.translatesAutoresizingMaskIntoConstraints = false
        bannerView.translatesAutoresizingMaskIntoConstraints = false
        panelView.translatesAutoresizingMaskIntoConstraints = false
        rowsContainer.translatesAutoresizingMaskIntoConstraints = false
        languagePickerView.translatesAutoresizingMaskIntoConstraints = false

        bannerView.isHidden = true
        panelView.isHidden = true
        languagePickerView.isHidden = true

        rowsContainer.axis = .vertical
        rowsContainer.alignment = .fill
        rowsContainer.distribution = .fillEqually
        rowsContainer.spacing = KeyboardMetrics.rowSpacing

        addSubview(toolbarView)
        addSubview(bannerView)
        addSubview(panelView)
        addSubview(rowsContainer)
        addSubview(alternatesPopup)
        addSubview(translationBubbleView)
        addSubview(languagePickerView)
        translationBubbleView.onClose = { [weak self] in
            self?.hideTranslationBubble()
        }

        let bannerHeight = bannerView.heightAnchor.constraint(equalToConstant: 0)
        let panelHeight = panelView.heightAnchor.constraint(equalToConstant: 0)
        bannerHeightConstraint = bannerHeight
        panelHeightConstraint = panelHeight

        NSLayoutConstraint.activate([
            toolbarView.topAnchor.constraint(equalTo: topAnchor),
            toolbarView.leadingAnchor.constraint(equalTo: leadingAnchor),
            toolbarView.trailingAnchor.constraint(equalTo: trailingAnchor),
            toolbarView.heightAnchor.constraint(equalToConstant: KeyboardMetrics.toolbarHeight),

            bannerView.topAnchor.constraint(equalTo: toolbarView.bottomAnchor),
            bannerView.leadingAnchor.constraint(equalTo: leadingAnchor),
            bannerView.trailingAnchor.constraint(equalTo: trailingAnchor),
            bannerHeight,

            panelView.topAnchor.constraint(equalTo: bannerView.bottomAnchor),
            panelView.leadingAnchor.constraint(equalTo: leadingAnchor),
            panelView.trailingAnchor.constraint(equalTo: trailingAnchor),
            panelHeight,

            rowsContainer.topAnchor.constraint(equalTo: panelView.bottomAnchor, constant: KeyboardMetrics.keysVerticalPadding),
            rowsContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: KeyboardMetrics.horizontalInset),
            rowsContainer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -KeyboardMetrics.horizontalInset),
            rowsContainer.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -KeyboardMetrics.keysVerticalPadding),

            languagePickerView.topAnchor.constraint(equalTo: topAnchor),
            languagePickerView.leadingAnchor.constraint(equalTo: leadingAnchor),
            languagePickerView.trailingAnchor.constraint(equalTo: trailingAnchor),
            languagePickerView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    // MARK: Language picker

    var isLanguagePickerVisible: Bool {
        !languagePickerView.isHidden
    }

    func showLanguagePicker(
        sourceID: String,
        targetID: String,
        availableLanguageIDs: [String],
        onConfirm: @escaping (String, String) -> Void,
        onInteraction: @escaping () -> Void
    ) {
        alternatesPopup.isHidden = true
        languagePickerView.onConfirm = onConfirm
        languagePickerView.onInteraction = onInteraction
        languagePickerView.configure(
            sourceID: sourceID,
            targetID: targetID,
            availableLanguageIDs: availableLanguageIDs
        )
        languagePickerView.isHidden = false
        bringSubviewToFront(languagePickerView)
        layoutIfNeeded()
        languagePickerView.layoutIfNeeded()
    }

    func hideLanguagePicker() {
        languagePickerView.isHidden = true
    }

    // MARK: Optional regions

    func setBannerVisible(_ visible: Bool) {
        guard visible != showsBanner else { return }
        showsBanner = visible
        bannerView.isHidden = !visible
        bannerHeightConstraint?.constant = visible ? KeyboardMetrics.bannerHeight : 0
        contentHeightDidChange?()
    }

    func setPanelState(_ state: KeyboardPanelState) {
        panelView.configure(state: state)
        let visible = state != .hidden
        guard visible != showsPanel else { return }
        showsPanel = visible
        panelView.isHidden = !visible
        panelHeightConstraint?.constant = visible ? KeyboardMetrics.panelHeight : 0
        contentHeightDidChange?()
    }

    // MARK: Keys

    func render(layout: KeyboardLayoutSpec, shiftState: ShiftState) {
        currentLanguage = layout.language
        alternatesPopup.isHidden = true
        translationBubbleKey = nil
        for view in rowsContainer.arrangedSubviews {
            rowsContainer.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        // The widest content row defines the shared key unit so every row on a
        // page uses the same key width. Without this, a 9-key row stretched to
        // the full width and looked misaligned next to a 10-key row.
        let contentRows = Array(layout.rows.dropLast())
        let reference = contentRows.max { lhs, rhs in
            let lhsWeight = totalWeight(of: lhs)
            let rhsWeight = totalWeight(of: rhs)
            if lhsWeight != rhsWeight { return lhsWeight < rhsWeight }
            return lhs.keys.count < rhs.keys.count
        }
        let referenceTotal = reference.map { totalWeight(of: $0) } ?? 1
        let referenceCount = reference?.keys.count ?? 1

        let contentRowCount = max(layout.rows.count - 1, 0)
        for (rowIndex, rowSpec) in layout.rows.enumerated() {
            let isBottomRow = rowIndex >= contentRowCount
            let isRTLContentRow = layout.contentIsRTL && !isBottomRow
            let row = makeRowView(
                rowSpec,
                isRTLContent: isRTLContentRow,
                language: layout.language,
                page: layout.page,
                shiftState: shiftState,
                referenceTotalWeight: isBottomRow ? totalWeight(of: rowSpec) : referenceTotal,
                referenceKeyCount: isBottomRow ? rowSpec.keys.count : referenceCount
            )
            rowsContainer.addArrangedSubview(row)
        }
    }

    private func totalWeight(of row: KeyboardRowSpec) -> Double {
        row.keys.reduce(0) { $0 + max($1.widthWeight, 0.0001) }
    }

    private func makeRowView(
        _ rowSpec: KeyboardRowSpec,
        isRTLContent: Bool,
        language: KeyboardLanguage,
        page: KeyboardPage,
        shiftState: ShiftState,
        referenceTotalWeight: Double,
        referenceKeyCount: Int
    ) -> UIView {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.backgroundColor = .clear
        // Key order is authored left-to-right. Arabic content rows are reversed
        // explicitly below, so the row must never be mirrored by a RTL system
        // locale (that would reverse QWERTY and double-reverse Arabic).
        row.semanticContentAttribute = .forceLeftToRight

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .fill
        stack.distribution = .fill
        stack.spacing = KeyboardMetrics.keySpacing
        stack.semanticContentAttribute = .forceLeftToRight
        stack.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: row.topAnchor),
            stack.bottomAnchor.constraint(equalTo: row.bottomAnchor),
            stack.centerXAnchor.constraint(equalTo: row.centerXAnchor)
        ])

        // Arabic content letters read right-to-left, but edge keys such as
        // Backspace keep their physical iOS position (right). Reverse only the
        // runs of character keys instead of the whole row.
        let orderedSpecs: [KeySpec]
        if isRTLContent {
            var reordered: [KeySpec] = []
            var run: [KeySpec] = []
            for key in rowSpec.keys {
                if key.kind.isCharacter {
                    run.append(key)
                } else {
                    reordered.append(contentsOf: run.reversed())
                    run.removeAll()
                    reordered.append(key)
                }
            }
            reordered.append(contentsOf: run.reversed())
            orderedSpecs = reordered
        } else {
            orderedSpecs = rowSpec.keys
        }

        for spec in orderedSpecs {
            var symbolOverride: String?
            var isActive = false
            if spec.kind == .shift {
                if language == .english {
                    symbolOverride = shiftState == .locked
                        ? "capslock.fill"
                        : (shiftState == .off ? "shift" : "shift.fill")
                    isActive = shiftState != .off
                } else {
                    symbolOverride = "shift.fill"
                    isActive = page == .arabicDiacritics
                }
            }

            let button = KeyboardKeyButton(spec: spec, symbolOverride: symbolOverride, isActive: isActive)
            if case .character = spec.kind {
                let longPress = UILongPressGestureRecognizer(
                    target: self,
                    action: #selector(characterLongPressed(_:))
                )
                longPress.minimumPressDuration = 0.35
                button.addGestureRecognizer(longPress)
            }
            switch spec.kind {
            case .backspace:
                button.addTarget(self, action: #selector(backspaceDown), for: .touchDown)
                button.addTarget(
                    self,
                    action: #selector(backspaceUp),
                    for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit]
                )
            default:
                button.addTarget(self, action: #selector(keyTapped(_:)), for: .touchUpInside)
            }

            if spec.kind == .shift {
                if language == .arabic {
                    button.accessibilityLabel = page == .arabicDiacritics
                        ? "العودة إلى الحروف العربية"
                        : "الحركات والهمزات العربية"
                } else {
                    switch shiftState {
                    case .locked: button.accessibilityLabel = "قفل الأحرف الكبيرة مفعّل"
                    case .oneShot: button.accessibilityLabel = "Shift مفعّل"
                    case .off: button.accessibilityLabel = "Shift"
                    }
                }
            } else if spec.kind == .layoutSwitch {
                button.accessibilityLabel = language == .english
                    ? "التبديل إلى لوحة المفاتيح العربية"
                    : "التبديل إلى لوحة المفاتيح الإنجليزية"
            }

            button.translatesAutoresizingMaskIntoConstraints = false
            stack.addArrangedSubview(button)
            if spec.kind == .translationBubble {
                translationBubbleKey = button
            }

            let ratio = CGFloat(max(spec.widthWeight, 0.0001) / referenceTotalWeight)
            button.widthAnchor.constraint(
                equalTo: row.widthAnchor,
                multiplier: ratio,
                constant: -ratio * CGFloat(referenceKeyCount - 1) * KeyboardMetrics.keySpacing
            ).isActive = true
        }
        return row
    }

    // MARK: Long-press alternates

    @objc private func characterLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard let button = recognizer.view as? KeyboardKeyButton else { return }
        switch recognizer.state {
        case .began:
            beginAlternates(for: button)
        case .changed:
            updateAlternates(with: recognizer)
        case .ended:
            commitAlternates()
        case .cancelled, .failed:
            hideAlternates()
        default:
            break
        }
    }

    private func beginAlternates(for button: KeyboardKeyButton) {
        guard case .character(let value) = button.spec.kind else { return }
        let characters = KeyAlternates.alternates(for: value, language: currentLanguage)
        guard !characters.isEmpty else { return }

        let selected = characters.firstIndex(of: value) ?? 0
        alternatesPopup.configure(characters: characters, selected: selected)

        let keyFrame = button.convert(button.bounds, to: self)
        let width = min(alternatesPopup.preferredWidth, bounds.width - 8)
        let height: CGFloat = 52
        let x = min(max(keyFrame.midX - width / 2, 4), bounds.width - width - 4)
        var y = keyFrame.minY - height - 6
        if y < 2 {
            y = keyFrame.maxY + 6
        }
        alternatesPopup.frame = CGRect(x: x, y: y, width: width, height: height)
        alternatesPopup.isHidden = false
        bringSubviewToFront(alternatesPopup)
        alternatesPopup.layoutIfNeeded()
    }

    private func updateAlternates(with recognizer: UILongPressGestureRecognizer) {
        guard !alternatesPopup.isHidden else { return }
        let point = recognizer.location(in: alternatesPopup)
        if let index = alternatesPopup.index(at: point) {
            alternatesPopup.highlight(index: index)
        }
    }

    private func commitAlternates() {
        guard !alternatesPopup.isHidden else { return }
        if let character = alternatesPopup.selectedCharacter {
            onAlternateCommitted?(character)
        }
        hideAlternates()
    }

    private func hideAlternates() {
        alternatesPopup.isHidden = true
    }

    // MARK: Translation bubble

    var isTranslationBubbleVisible: Bool {
        !translationBubbleView.isHidden
    }

    var hasTranslationBubbleContent: Bool {
        translationBubbleView.hasContent
    }

    func setTranslationBubbleLoading(_ loading: Bool) {
        translationBubbleKey?.setTranslationLoading(loading)
    }

    func showTranslationBubble(text: String, isError: Bool = false) {
        guard !isLanguagePickerVisible else { return }
        translationBubbleView.configure(text: text, isError: isError)
        guard let key = translationBubbleKey else { return }

        let keyFrame = key.convert(key.bounds, to: self)
        let maxWidth = min(320, max(bounds.width - 16, 120))
        let width = translationBubbleView.preferredWidth(maxWidth: maxWidth)
        let desiredHeight = translationBubbleView.preferredHeight(forWidth: width)
        let topMargin: CGFloat = 4
        let gap: CGFloat = 6
        let availableAbove = max(keyFrame.minY - gap - topMargin, 0)
        let availableBelow = max(bounds.height - keyFrame.maxY - gap - topMargin, 0)
        let placeAbove = availableAbove >= availableBelow
        let height = min(desiredHeight, max(placeAbove ? availableAbove : availableBelow, 1))
        var x = keyFrame.midX - width / 2
        x = min(max(x, 8), max(bounds.width - width - 8, 8))
        let y = placeAbove
            ? max(keyFrame.minY - gap - height, topMargin)
            : min(keyFrame.maxY + gap, bounds.height - topMargin - height)
        translationBubbleView.frame = CGRect(x: x, y: y, width: width, height: height)
        translationBubbleView.tailX = min(max(keyFrame.midX - x, 16), width - 16)
        translationBubbleView.alpha = 0
        translationBubbleView.isHidden = false
        bringSubviewToFront(translationBubbleView)
        translationBubbleView.layoutIfNeeded()
        UIView.animate(withDuration: 0.18) {
            self.translationBubbleView.alpha = 1
        }
    }

    func clearTranslationBubbleContent() {
        translationBubbleView.clearContent()
        setTranslationBubbleLoading(false)
    }

    func showExistingTranslationBubble() {
        guard !isLanguagePickerVisible, translationBubbleView.hasContent else { return }
        translationBubbleView.isHidden = false
        bringSubviewToFront(translationBubbleView)
    }

    func hideTranslationBubble() {
        translationBubbleView.isHidden = true
        setTranslationBubbleLoading(false)
    }

    // MARK: Events

    @objc private func keyTapped(_ sender: KeyboardKeyButton) {
        onKeyTap?(sender.spec, sender)
    }

    @objc private func backspaceDown() {
        onBackspacePress?(true)
    }

    @objc private func backspaceUp() {
        onBackspacePress?(false)
    }
}
