import UIKit

/// What the translation panel currently shows. Kept small and explicit so the
/// keyboard can size itself and never leaves a stale panel on screen.
enum KeyboardPanelState: Equatable {
    case hidden
    case loading
    case result(TranslationResult, replaceableSource: String?)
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

        loadingLabel.text = "Translating…"
        loadingLabel.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        loadingLabel.textColor = KeyboardTheme.keyText

        loadingDetailLabel.text = "Offline phrasebook · exact phrases only"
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
        cancelButton.configuration = makeActionConfiguration(title: "Cancel", systemImage: "xmark", style: .secondary)
        cancelButton.accessibilityLabel = "Cancel translation"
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
        dismissIconButton.accessibilityLabel = "Dismiss translation"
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

        insertButton.translatesAutoresizingMaskIntoConstraints = false
        insertButton.configuration = makeActionConfiguration(title: "Insert", systemImage: "arrow.down.to.line", style: .primary)
        insertButton.accessibilityLabel = "Insert translation"
        insertButton.accessibilityHint = "Inserts the translated text at the cursor"
        insertButton.addTarget(self, action: #selector(insertTapped), for: .touchUpInside)

        copyButton.translatesAutoresizingMaskIntoConstraints = false
        resetCopyButton()
        copyButton.addTarget(self, action: #selector(copyTapped), for: .touchUpInside)

        replaceButton.translatesAutoresizingMaskIntoConstraints = false
        replaceButton.configuration = makeActionConfiguration(
            title: "Replace",
            systemImage: "arrow.triangle.2.circlepath",
            style: .secondary
        )
        replaceButton.accessibilityLabel = "Replace source text with translation"
        replaceButton.accessibilityHint = "Only offered for short source text that is still immediately before the cursor"
        replaceButton.addTarget(self, action: #selector(replaceTapped), for: .touchUpInside)

        dismissActionButton.translatesAutoresizingMaskIntoConstraints = false
        dismissActionButton.configuration = makeActionConfiguration(title: "Dismiss", systemImage: nil, style: .quiet)
        dismissActionButton.accessibilityLabel = "Dismiss"
        dismissActionButton.addTarget(self, action: #selector(dismissTapped), for: .touchUpInside)

        for button in [insertButton, copyButton, replaceButton, dismissActionButton] {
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
        [insertButton, copyButton, replaceButton, actionSpacer, dismissActionButton].forEach {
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
        case .error(let message, let badge):
            activityIndicator.stopAnimating()
            loadingContainer.isHidden = true
            contentContainer.isHidden = false
            accessibilityElementsHidden = false
            configureError(message: message, badge: badge)
        }
    }

    private func configureResult(_ result: TranslationResult, replaceableSource: String?) {
        headerLabel.text = "\(shortName(for: result.sourceLanguageID)) → \(shortName(for: result.targetLanguageID))"

        let badgeText: String
        let badgeColor: UIColor
        switch result.quality {
        case .experimental:
            badgeText = "EXPERIMENTAL · UNVERIFIED"
            badgeColor = KeyboardTheme.experimentalText
        case .phrasebookOnly:
            badgeText = "LIMITED · PHRASEBOOK"
            badgeColor = KeyboardTheme.warningText
        case .general:
            badgeText = "GENERAL"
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
            ? "Experimental Iraqi Arabic, not validated by native speakers. From the offline phrasebook."
            : "Limited to exact phrases from the offline phrasebook."

        insertButton.isHidden = false
        copyButton.isHidden = false
        replaceButton.isHidden = replaceableSource == nil
        dismissActionButton.isHidden = true
    }

    private func configureError(message: String, badge: String) {
        headerLabel.text = "Not translated"
        applyBadge(
            text: badge,
            color: badge.hasPrefix("LIMITED") ? KeyboardTheme.warningText : KeyboardTheme.errorText
        )

        messageLabel.font = UIFont.systemFont(ofSize: 13, weight: .regular)
        messageLabel.numberOfLines = 3
        messageLabel.lineBreakMode = .byTruncatingTail
        messageLabel.textAlignment = .natural
        messageLabel.semanticContentAttribute = .forceLeftToRight
        messageLabel.text = message
        messageLabel.accessibilityLabel = "Translation not available. \(message)"
        messageLabel.accessibilityHint = nil

        insertButton.isHidden = true
        copyButton.isHidden = true
        replaceButton.isHidden = true
        dismissActionButton.isHidden = false
    }

    private func applyBadge(text: String, color: UIColor) {
        badgeLabel.text = text
        badgeLabel.textColor = color
        badgeLabel.backgroundColor = color.withAlphaComponent(0.15)
    }

    func showCopiedConfirmation() {
        guard case .result = currentState else { return }
        copyButton.configuration = makeActionConfiguration(title: "Copied", systemImage: "checkmark", style: .secondary)
        copyButton.accessibilityLabel = "Copied translation"
        copyResetWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.copyResetWorkItem = nil
            guard case .result = self.currentState else { return }
            self.resetCopyButton()
        }
        copyResetWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: work)
    }

    private func resetCopyButton() {
        copyButton.configuration = makeActionConfiguration(title: "Copy", systemImage: "doc.on.doc", style: .secondary)
        copyButton.accessibilityLabel = "Copy translation"
        copyButton.accessibilityHint = "Copies the translated text to the clipboard"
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
        case "en": return "English"
        case "ar": return "Arabic"
        case "ar-IQ": return "Iraqi Arabic"
        default: return TranslationLanguage.language(for: languageID)?.englishName ?? languageID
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
