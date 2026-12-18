import UIKit

/// What the translation panel currently shows. Kept small and explicit so the
/// keyboard can size itself and never leaves a stale panel on screen.
enum KeyboardPanelState: Equatable {
    case hidden
    case loading
    case result(TranslationResult, replaceableSource: String?)
    /// The source text was already replaced by the translation; the panel
    /// offers Undo, Copy, and Dismiss instead of Insert/Replace.
    case replaced(TranslationResult)
    case error(message: String, badge: String)
}

/// Adaptive-height panel between the toolbar and the keys. It shows only:
/// - a loading state with Cancel,
/// - a phrasebook result (badge, two lines of translated text, Insert / Copy /
///   optional Replace / Dismiss), or
/// - an explicit, labelled error.
///
/// No result is ever inserted or copied without a user tap. Raw text is not
/// logged by this view.
final class KeyboardResultPanelView: UIView {
    var onInsert: (() -> Void)?
    var onCopy: (() -> Void)?
    var onReplace: (() -> Void)?
    var onUndo: (() -> Void)?
    var onDismiss: (() -> Void)?
    var onCancel: (() -> Void)?

    private let separator = UIView()
    private let loadingContainer = UIStackView()
    private let activityIndicator = UIActivityIndicatorView(style: .medium)
    private let loadingLabel = UILabel()
    private let loadingDetailLabel = UILabel()
    private let labelsStack = UIStackView()
    private let loadingSpacer = UIView()
    private let cancelButton = UIButton(type: .system)

    private let contentContainer = UIStackView()
    private let headerRow = UIStackView()
    private let headerLabel = UILabel()
    private let badgeLabel = PaddedBadgeLabel()
    private let headerSpacer = UIView()
    private let dismissIconButton = UIButton(type: .system)
    private let messageLabel = UILabel()
    private let actionsContainer = UIStackView()
    private let undoButton = UIButton(type: .system)
    private let insertButton = UIButton(type: .system)
    private let copyButton = UIButton(type: .system)
    private let replaceButton = UIButton(type: .system)
    private let actionSpacer = UIView()
    private let dismissActionButton = UIButton(type: .system)

    private var currentState: KeyboardPanelState = .hidden
    private var copyResetWorkItem: DispatchWorkItem?

    private enum ActionStyle {
        case primary
        case secondary
        case quiet
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("KeyboardResultPanelView is created in code")
    }

    // MARK: Setup

    private func setup() {
        backgroundColor = KeyboardTheme.panelBackground

        separator.backgroundColor = KeyboardTheme.separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(separator)
        NSLayoutConstraint.activate([
            separator.topAnchor.constraint(equalTo: topAnchor),
            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            separator.heightAnchor.constraint(equalToConstant: 1)
        ])

        configureLoading()
        configureContent()
        configure(state: .hidden)
    }

    private func configureLoading() {
        activityIndicator.color = KeyboardTheme.secondaryText
        activityIndicator.hidesWhenStopped = true

        loadingLabel.text = "جارٍ الترجمة…"
        loadingLabel.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        loadingLabel.textColor = KeyboardTheme.keyText

        loadingDetailLabel.text = "كتاب العبارات دون اتصال · عبارات محددة فقط"
        loadingDetailLabel.font = UIFont.systemFont(ofSize: 10, weight: .regular)
        loadingDetailLabel.textColor = KeyboardTheme.secondaryText

        labelsStack.axis = .vertical
        labelsStack.alignment = .leading
        labelsStack.spacing = 1
        labelsStack.addArrangedSubview(loadingLabel)
        labelsStack.addArrangedSubview(loadingDetailLabel)

        loadingSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        loadingSpacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.configuration = makeActionConfiguration(title: "إلغاء", systemImage: "xmark", style: .secondary)
        cancelButton.accessibilityLabel = "إلغاء الترجمة"
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        cancelButton.heightAnchor.constraint(equalToConstant: 27).isActive = true

        loadingContainer.axis = .horizontal
        loadingContainer.alignment = .center
        loadingContainer.spacing = 8
        loadingContainer.translatesAutoresizingMaskIntoConstraints = false
        [activityIndicator, labelsStack, loadingSpacer, cancelButton].forEach {
            loadingContainer.addArrangedSubview($0)
        }
        addSubview(loadingContainer)
        NSLayoutConstraint.activate([
            loadingContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            loadingContainer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            loadingContainer.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        loadingContainer.isHidden = true
    }

    private func configureContent() {
        headerLabel.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
        headerLabel.textColor = KeyboardTheme.secondaryText
        headerLabel.lineBreakMode = .byTruncatingTail
        headerLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        badgeLabel.font = UIFont.systemFont(ofSize: 9, weight: .bold)
        badgeLabel.layer.cornerRadius = 4
        badgeLabel.clipsToBounds = true
        badgeLabel.setContentHuggingPriority(.required, for: .horizontal)
        badgeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        headerSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        headerSpacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        var dismissIconConfiguration = UIButton.Configuration.plain()
        dismissIconConfiguration.image = UIImage(
            systemName: "xmark",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .bold)
        )
        dismissIconConfiguration.baseForegroundColor = KeyboardTheme.secondaryText
        dismissIconConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 5, leading: 5, bottom: 5, trailing: 5)
        dismissIconButton.translatesAutoresizingMaskIntoConstraints = false
        dismissIconButton.configuration = dismissIconConfiguration
        dismissIconButton.accessibilityLabel = "تجاهل الترجمة"
        dismissIconButton.addTarget(self, action: #selector(dismissTapped), for: .touchUpInside)

        headerRow.axis = .horizontal
        headerRow.alignment = .center
        headerRow.spacing = 6
        headerRow.translatesAutoresizingMaskIntoConstraints = false
        [headerLabel, badgeLabel, headerSpacer, dismissIconButton].forEach {
            headerRow.addArrangedSubview($0)
        }
        NSLayoutConstraint.activate([
            headerRow.heightAnchor.constraint(equalToConstant: 22),
            dismissIconButton.widthAnchor.constraint(equalToConstant: 22),
            dismissIconButton.heightAnchor.constraint(equalToConstant: 22)
        ])

        messageLabel.isAccessibilityElement = true
        messageLabel.numberOfLines = 3
        messageLabel.lineBreakMode = .byTruncatingTail
        messageLabel.textColor = KeyboardTheme.keyText
        messageLabel.translatesAutoresizingMaskIntoConstraints = false

        undoButton.translatesAutoresizingMaskIntoConstraints = false
        undoButton.configuration = makeActionConfiguration(
            title: "تراجع",
            systemImage: "arrow.uturn.backward",
            style: .secondary
        )
        undoButton.accessibilityLabel = "تراجع عن الاستبدال"
        undoButton.addTarget(self, action: #selector(undoTapped), for: .touchUpInside)

        insertButton.translatesAutoresizingMaskIntoConstraints = false
        insertButton.configuration = makeActionConfiguration(title: "إدراج", systemImage: "arrow.down.to.line", style: .primary)
        insertButton.accessibilityLabel = "إدراج الترجمة"
        insertButton.accessibilityHint = "يُدرج النص المترجم عند المؤشر"
        insertButton.addTarget(self, action: #selector(insertTapped), for: .touchUpInside)

        copyButton.translatesAutoresizingMaskIntoConstraints = false
        resetCopyButton()
        copyButton.addTarget(self, action: #selector(copyTapped), for: .touchUpInside)

        replaceButton.translatesAutoresizingMaskIntoConstraints = false
        replaceButton.configuration = makeActionConfiguration(
            title: "استبدال",
            systemImage: "arrow.triangle.2.circlepath",
            style: .secondary
        )
        replaceButton.accessibilityLabel = "استبدال النص المصدر بالترجمة"
        replaceButton.accessibilityHint = "يُعرض فقط للنص المصدر القصير الذي لا يزال قبل المؤشر مباشرةً"
        replaceButton.addTarget(self, action: #selector(replaceTapped), for: .touchUpInside)

        dismissActionButton.translatesAutoresizingMaskIntoConstraints = false
        dismissActionButton.configuration = makeActionConfiguration(title: "تجاهل", systemImage: nil, style: .quiet)
        dismissActionButton.accessibilityLabel = "تجاهل"
        dismissActionButton.addTarget(self, action: #selector(dismissTapped), for: .touchUpInside)

        for button in [undoButton, insertButton, copyButton, replaceButton, dismissActionButton] {
            button.heightAnchor.constraint(equalToConstant: 27).isActive = true
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
        }

        actionSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        actionSpacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        actionsContainer.axis = .horizontal
        actionsContainer.alignment = .center
        actionsContainer.spacing = 6
        actionsContainer.translatesAutoresizingMaskIntoConstraints = false
        [undoButton, insertButton, copyButton, replaceButton, actionSpacer, dismissActionButton].forEach {
            actionsContainer.addArrangedSubview($0)
        }
        actionsContainer.heightAnchor.constraint(equalToConstant: 27).isActive = true

        contentContainer.axis = .vertical
        contentContainer.alignment = .fill
        contentContainer.spacing = 3
        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        [headerRow, messageLabel, actionsContainer].forEach {
            contentContainer.addArrangedSubview($0)
        }
        addSubview(contentContainer)
        NSLayoutConstraint.activate([
            contentContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            contentContainer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            contentContainer.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            contentContainer.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5)
        ])
        contentContainer.isHidden = true
    }

    // MARK: State

    func configure(state: KeyboardPanelState) {
        currentState = state
        copyResetWorkItem?.cancel()
        copyResetWorkItem = nil
        resetCopyButton()

        switch state {
        case .hidden:
            activityIndicator.stopAnimating()
            loadingContainer.isHidden = true
            contentContainer.isHidden = true
            accessibilityElementsHidden = true
        case .loading:
            activityIndicator.startAnimating()
            loadingContainer.isHidden = false
            contentContainer.isHidden = true
            accessibilityElementsHidden = false
        case .result(let result, let replaceableSource):
            activityIndicator.stopAnimating()
            loadingContainer.isHidden = true
            contentContainer.isHidden = false
            accessibilityElementsHidden = false
            configureResult(result, replaceableSource: replaceableSource)
        case .replaced(let result):
            activityIndicator.stopAnimating()
            loadingContainer.isHidden = true
            contentContainer.isHidden = false
            accessibilityElementsHidden = false
            configureReplaced(result)
        case .error(let message, let badge):
            activityIndicator.stopAnimating()
            loadingContainer.isHidden = true
            contentContainer.isHidden = false
            accessibilityElementsHidden = false
            configureError(message: message, badge: badge)
        }
    }

    private func configureResult(_ result: TranslationResult, replaceableSource: String?) {
        configureResultContent(result)

        insertButton.isHidden = false
        copyButton.isHidden = false
        undoButton.isHidden = true
        replaceButton.isHidden = replaceableSource == nil
        dismissActionButton.isHidden = true
    }

    private func configureReplaced(_ result: TranslationResult) {
        configureResultContent(result)

        insertButton.isHidden = true
        copyButton.isHidden = false
        undoButton.isHidden = false
        replaceButton.isHidden = true
        dismissActionButton.isHidden = true
    }

    private func configureResultContent(_ result: TranslationResult) {
        headerLabel.text = "\(shortName(for: result.sourceLanguageID)) ← \(shortName(for: result.targetLanguageID))"

        let badgeText: String
        let badgeColor: UIColor
        switch result.quality {
        case .experimental:
            badgeText = "تجريبية · غير مُتحقَّق منها"
            badgeColor = KeyboardTheme.experimentalText
        case .phrasebookOnly:
            badgeText = "محدودة · كتاب العبارات"
            badgeColor = KeyboardTheme.warningText
        case .general:
            badgeText = "عامة"
            badgeColor = KeyboardTheme.successText
        }
        applyBadge(text: badgeText, color: badgeColor)

        let isRTL = TranslationLanguage.language(for: result.targetLanguageID)?.direction == .rtl
        messageLabel.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        messageLabel.numberOfLines = 2
        messageLabel.lineBreakMode = .byTruncatingTail
        messageLabel.textAlignment = .natural
        messageLabel.semanticContentAttribute = isRTL ? .forceRightToLeft : .forceLeftToRight
        messageLabel.text = result.translatedText
        messageLabel.accessibilityLabel = result.translatedText
        messageLabel.accessibilityHint = result.quality == .experimental
            ? "عربية عراقية تجريبية، لم يتحقق منها متحدثون أصليون. من كتاب العبارات دون اتصال."
            : "محدودة بالعبارات المحددة من كتاب العبارات دون اتصال."
    }

    private func configureError(message: String, badge: String) {
        headerLabel.text = "لم تُترجم"
        applyBadge(
            text: badge,
            color: badge.hasPrefix("محدودة") ? KeyboardTheme.warningText : KeyboardTheme.errorText
        )

        messageLabel.font = UIFont.systemFont(ofSize: 13, weight: .regular)
        messageLabel.numberOfLines = 3
        messageLabel.lineBreakMode = .byTruncatingTail
        messageLabel.textAlignment = .natural
        messageLabel.semanticContentAttribute = .forceRightToLeft
        messageLabel.text = message
        messageLabel.accessibilityLabel = "الترجمة غير متاحة. \(message)"
        messageLabel.accessibilityHint = nil

        insertButton.isHidden = true
        copyButton.isHidden = true
        undoButton.isHidden = true
        replaceButton.isHidden = true
        dismissActionButton.isHidden = false
    }

    private func applyBadge(text: String, color: UIColor) {
        badgeLabel.text = text
        badgeLabel.textColor = color
        badgeLabel.backgroundColor = color.withAlphaComponent(0.15)
    }

    func showCopiedConfirmation() {
        guard hasResultActions else { return }
        copyButton.configuration = makeActionConfiguration(title: "تم النسخ", systemImage: "checkmark", style: .secondary)
        copyButton.accessibilityLabel = "نُسخت الترجمة"
        copyResetWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.copyResetWorkItem = nil
            guard self.hasResultActions else { return }
            self.resetCopyButton()
        }
        copyResetWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: work)
    }

    private var hasResultActions: Bool {
        switch currentState {
        case .result, .replaced:
            return true
        default:
            return false
        }
    }

    private func resetCopyButton() {
        copyButton.configuration = makeActionConfiguration(title: "نسخ", systemImage: "doc.on.doc", style: .secondary)
        copyButton.accessibilityLabel = "نسخ الترجمة"
        copyButton.accessibilityHint = "ينسخ النص المترجم إلى الحافظة"
    }

    // MARK: Configuration helpers

    private func makeActionConfiguration(
        title: String,
        systemImage: String?,
        style: ActionStyle
    ) -> UIButton.Configuration {
        var configuration = UIButton.Configuration.plain()
        configuration.title = title
        if let systemImage {
            configuration.image = UIImage(
                systemName: systemImage,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
            )
            configuration.imagePadding = 3
        }
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 9, bottom: 4, trailing: 9)
        switch style {
        case .primary:
            configuration.baseForegroundColor = KeyboardTheme.accentText
            configuration.background.backgroundColor = KeyboardTheme.accent
        case .secondary:
            configuration.baseForegroundColor = KeyboardTheme.keyText
            configuration.background.backgroundColor = KeyboardTheme.specialKeyBackground
        case .quiet:
            configuration.baseForegroundColor = KeyboardTheme.secondaryText
            configuration.background.backgroundColor = .clear
        }
        configuration.background.cornerRadius = 6
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = UIFont.systemFont(ofSize: 12, weight: .bold)
            return outgoing
        }
        return configuration
    }

    private func shortName(for languageID: String) -> String {
        switch languageID {
        case "en": return "الإنجليزية"
        case "ar": return "العربية"
        case "ar-IQ": return "العربية العراقية"
        default: return TranslationLanguage.language(for: languageID)?.arabicName ?? languageID
        }
    }

    // MARK: Actions

    @objc private func insertTapped() {
        onInsert?()
    }

    @objc private func copyTapped() {
        onCopy?()
    }

    @objc private func replaceTapped() {
        onReplace?()
    }

    @objc private func undoTapped() {
        onUndo?()
    }

    @objc private func dismissTapped() {
        onDismiss?()
    }

    @objc private func cancelTapped() {
        onCancel?()
    }
}

/// Small capsule-style badge with horizontal/vertical padding.
private final class PaddedBadgeLabel: UILabel {
    private let textInsets = UIEdgeInsets(top: 2, left: 5, bottom: 2, right: 5)

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: textInsets))
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(
            width: size.width + textInsets.left + textInsets.right,
            height: size.height + textInsets.top + textInsets.bottom
        )
    }
}
