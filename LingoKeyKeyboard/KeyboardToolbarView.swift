import UIKit

protocol KeyboardToolbarViewDelegate: AnyObject {
    func toolbarDidSelectSource(_ languageID: String)
    func toolbarDidSelectTarget(_ languageID: String)
    func toolbarDidTapSwap()
    func toolbarDidTapTranslate()
    func toolbarDidTapClipboard()
    func toolbarDidTapDismiss()
}

/// Compact toolbar shown above the keyboard: source/target phrasebook menus,
/// swap, Translate, explicit clipboard translate, and dismiss.
final class KeyboardToolbarView: UIView {
    weak var delegate: KeyboardToolbarViewDelegate?

    private let stack = UIStackView()
    private let sourceButton = UIButton(type: .system)
    private let targetButton = UIButton(type: .system)
    private let swapButton = UIButton(type: .system)
    private let translateButton = UIButton(type: .system)
    private let clipboardButton = UIButton(type: .system)
    private let dismissButton = UIButton(type: .system)

    private var sourceID = "en"
    private var targetID = "ar"

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("KeyboardToolbarView is created in code")
    }

    func update(sourceID: String, targetID: String) {
        self.sourceID = sourceID
        self.targetID = targetID

        sourceButton.configuration = makeConfiguration(
            title: shortCode(sourceID),
            systemImage: "chevron.down",
            background: KeyboardTheme.specialKeyBackground,
            foreground: KeyboardTheme.keyText,
            font: UIFont.systemFont(ofSize: 13, weight: .bold),
            imagePlacement: .trailing,
            leadingInset: 6,
            trailingInset: 5
        )
        targetButton.configuration = makeConfiguration(
            title: shortCode(targetID),
            systemImage: "chevron.down",
            background: KeyboardTheme.specialKeyBackground,
            foreground: KeyboardTheme.keyText,
            font: UIFont.systemFont(ofSize: 13, weight: .bold),
            imagePlacement: .trailing,
            leadingInset: 6,
            trailingInset: 5
        )
        sourceButton.menu = makeLanguageMenu(selectedID: sourceID, title: "Translate from", isSource: true)
        targetButton.menu = makeLanguageMenu(selectedID: targetID, title: "Translate to", isSource: false)
        sourceButton.accessibilityLabel = "Source language: \(longTitle(sourceID))"
        targetButton.accessibilityLabel = "Target language: \(longTitle(targetID))"
        sourceButton.accessibilityHint = "Shows the phrasebook source languages"
        targetButton.accessibilityHint = "Shows the phrasebook target languages"
    }

    // MARK: Setup

    private func setup() {
        backgroundColor = KeyboardTheme.toolbarBackground
        translatesAutoresizingMaskIntoConstraints = false

        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 5
        stack.distribution = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        sourceButton.showsMenuAsPrimaryAction = true
        targetButton.showsMenuAsPrimaryAction = true

        swapButton.configuration = makeConfiguration(
            title: nil,
            systemImage: "arrow.left.arrow.right",
            background: KeyboardTheme.specialKeyBackground,
            foreground: KeyboardTheme.keyText,
            font: UIFont.systemFont(ofSize: 13, weight: .semibold)
        )
        swapButton.accessibilityLabel = "Swap languages"

        translateButton.configuration = makeConfiguration(
            title: "Translate",
            systemImage: "character.bubble.fill",
            background: KeyboardTheme.accent,
            foreground: KeyboardTheme.accentText,
            font: UIFont.systemFont(ofSize: 13, weight: .semibold),
            leadingInset: 8,
            trailingInset: 8
        )
        translateButton.accessibilityLabel = "Translate"
        translateButton.accessibilityHint = "Translates text before the cursor using the offline phrasebook, or translates the selected clipboard text"

        clipboardButton.configuration = makeConfiguration(
            title: nil,
            systemImage: "doc.on.clipboard",
            background: KeyboardTheme.specialKeyBackground,
            foreground: KeyboardTheme.keyText,
            font: UIFont.systemFont(ofSize: 13, weight: .semibold)
        )
        clipboardButton.accessibilityLabel = "Translate copied text"
        clipboardButton.accessibilityHint = "Reads the clipboard once and translates it with the offline phrasebook"

        dismissButton.configuration = makeConfiguration(
            title: nil,
            systemImage: "chevron.down",
            background: KeyboardTheme.specialKeyBackground,
            foreground: KeyboardTheme.keyText,
            font: UIFont.systemFont(ofSize: 13, weight: .bold)
        )
        dismissButton.accessibilityLabel = "Dismiss keyboard"

        let buttons = [sourceButton, swapButton, targetButton, translateButton, clipboardButton, dismissButton]
        for button in buttons {
            button.translatesAutoresizingMaskIntoConstraints = false
            stack.addArrangedSubview(button)
        }

        for button in [sourceButton, swapButton, targetButton, clipboardButton, dismissButton] {
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        translateButton.setContentHuggingPriority(.defaultLow, for: .horizontal)
        translateButton.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        swapButton.addTarget(self, action: #selector(swapTapped), for: .touchUpInside)
        translateButton.addTarget(self, action: #selector(translateTapped), for: .touchUpInside)
        clipboardButton.addTarget(self, action: #selector(clipboardTapped), for: .touchUpInside)
        dismissButton.addTarget(self, action: #selector(dismissTapped), for: .touchUpInside)

        update(sourceID: sourceID, targetID: targetID)
    }

    private func makeConfiguration(
        title: String?,
        systemImage: String?,
        background: UIColor,
        foreground: UIColor,
        font: UIFont,
        imagePlacement: NSDirectionalRectEdge = .leading,
        leadingInset: CGFloat = 6,
        trailingInset: CGFloat = 6
    ) -> UIButton.Configuration {
        var configuration = UIButton.Configuration.plain()
        configuration.title = title
        if let systemImage {
            configuration.image = UIImage(
                systemName: systemImage,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .bold)
            )
            configuration.imagePlacement = imagePlacement
            configuration.imagePadding = 3
        }
        configuration.baseForegroundColor = foreground
        configuration.baseBackgroundColor = .clear
        configuration.background.backgroundColor = background
        configuration.background.cornerRadius = 7
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: 6, leading: leadingInset, bottom: 6, trailing: trailingInset
        )
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = font
            return outgoing
        }
        return configuration
    }

    // MARK: Menus

    private func makeLanguageMenu(selectedID: String, title: String, isSource: Bool) -> UIMenu {
        let actions = TranslationLanguage.phrasebookLanguageIDs.map { languageID -> UIAction in
            let state: UIMenuElement.State = languageID == selectedID ? .on : .off
            return UIAction(title: longTitle(languageID), state: state) { [weak self] _ in
                guard let self else { return }
                if isSource {
                    self.delegate?.toolbarDidSelectSource(languageID)
                } else {
                    self.delegate?.toolbarDidSelectTarget(languageID)
                }
            }
        }
        return UIMenu(title: title, children: actions)
    }

    private func shortCode(_ languageID: String) -> String {
        switch languageID {
        case "en": return "EN"
        case "ar": return "AR"
        case "ar-IQ": return "IQ"
        default: return languageID.uppercased()
        }
    }

    private func longTitle(_ languageID: String) -> String {
        switch languageID {
        case "en": return "English"
        case "ar": return "Arabic — Modern Standard"
        case "ar-IQ": return "Iraqi Arabic — experimental"
        default: return languageID
        }
    }

    // MARK: Actions

    @objc private func swapTapped() {
        delegate?.toolbarDidTapSwap()
    }

    @objc private func translateTapped() {
        delegate?.toolbarDidTapTranslate()
    }

    @objc private func clipboardTapped() {
        delegate?.toolbarDidTapClipboard()
    }

    @objc private func dismissTapped() {
        delegate?.toolbarDidTapDismiss()
    }
}
