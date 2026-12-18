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
    /// Long-press on the clipboard button: lets the user manage clipboard
    /// suggestions when the app's shared settings are unavailable.
    var onClipboardLongPress: (() -> Void)?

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
        sourceButton.menu = makeLanguageMenu(selectedID: sourceID, title: "الترجمة من", isSource: true)
        targetButton.menu = makeLanguageMenu(selectedID: targetID, title: "الترجمة إلى", isSource: false)
        sourceButton.accessibilityLabel = "لغة المصدر: \(longTitle(sourceID))"
        targetButton.accessibilityLabel = "لغة الهدف: \(longTitle(targetID))"
        sourceButton.accessibilityHint = "يعرض لغات المصدر في كتاب العبارات"
        targetButton.accessibilityHint = "يعرض لغات الهدف في كتاب العبارات"
    }

    // MARK: Setup

    private func setup() {
        backgroundColor = KeyboardTheme.toolbarBackground
        translatesAutoresizingMaskIntoConstraints = false

        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 5
        stack.distribution = .fill
        stack.semanticContentAttribute = .forceRightToLeft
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
        swapButton.accessibilityLabel = "تبديل اللغتين"

        translateButton.configuration = makeConfiguration(
            title: "ترجمة",
            systemImage: "character.bubble.fill",
            background: KeyboardTheme.accent,
            foreground: KeyboardTheme.accentText,
            font: UIFont.systemFont(ofSize: 13, weight: .semibold),
            leadingInset: 8,
            trailingInset: 8
        )
        translateButton.accessibilityLabel = "ترجمة"
        translateButton.accessibilityHint = "يترجم النص قبل المؤشر بكتاب العبارات دون اتصال، أو يترجم نص الحافظة المحدد"

        clipboardButton.configuration = makeConfiguration(
            title: nil,
            systemImage: "doc.on.clipboard",
            background: KeyboardTheme.specialKeyBackground,
            foreground: KeyboardTheme.keyText,
            font: UIFont.systemFont(ofSize: 13, weight: .semibold)
        )
        clipboardButton.accessibilityLabel = "ترجمة النص المنسوخ"
        clipboardButton.accessibilityHint = "يقرأ الحافظة مرة واحدة ويترجمها بكتاب العبارات دون اتصال"

        dismissButton.configuration = makeConfiguration(
            title: nil,
            systemImage: "chevron.down",
            background: KeyboardTheme.specialKeyBackground,
            foreground: KeyboardTheme.keyText,
            font: UIFont.systemFont(ofSize: 13, weight: .bold)
        )
        dismissButton.accessibilityLabel = "إخفاء لوحة المفاتيح"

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
        clipboardButton.addGestureRecognizer(
            UILongPressGestureRecognizer(target: self, action: #selector(clipboardLongPressed(_:)))
        )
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
        case "en": return "الإنجليزية"
        case "ar": return "العربية — الفصحى"
        case "ar-IQ": return "العربية العراقية — تجريبية"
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

    @objc private func clipboardLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else { return }
        onClipboardLongPress?()
    }

    @objc private func dismissTapped() {
        delegate?.toolbarDidTapDismiss()
    }
}
