import UIKit

protocol KeyboardToolbarViewDelegate: AnyObject {
    func toolbarDidSelectSource(_ languageID: String)
    func toolbarDidSelectTarget(_ languageID: String)
    func toolbarDidTapSwap()
    func toolbarDidTapTranslate()
}

/// Compact toolbar shown above the keyboard: source/target phrasebook menus,
/// swap, Translate, and dismiss.
final class KeyboardToolbarView: UIView {
    weak var delegate: KeyboardToolbarViewDelegate?

    private let stack = UIStackView()
    private let sourceButton = UIButton(type: .system)
    private let targetButton = UIButton(type: .system)
    private let swapButton = UIButton(type: .system)
    private let translateButton = UIButton(type: .system)

    private var sourceID = "en"
    private var targetID = "ar"
    private var availableLanguageIDs: [String] = TranslationLanguage.phrasebookLanguageIDs

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("KeyboardToolbarView is created in code")
    }

    func update(
        sourceID: String,
        targetID: String,
        availableLanguageIDs: [String] = TranslationLanguage.phrasebookLanguageIDs
    ) {        self.sourceID = sourceID
        self.targetID = targetID
        self.availableLanguageIDs = availableLanguageIDs

        sourceButton.configuration = makeConfiguration(
            title: shortCode(sourceID),
            systemImage: nil,
            background: KeyboardTheme.specialKeyBackground,
            foreground: KeyboardTheme.keyText,
            font: UIFont.systemFont(ofSize: 13, weight: .bold),
            imagePlacement: .leading,
            leadingInset: 6,
            trailingInset: 6
        )
        sourceButton.configuration?.image = circularFlagImage(for: sourceID)
        sourceButton.configuration?.imagePadding = 3
        targetButton.configuration = makeConfiguration(
            title: shortCode(targetID),
            systemImage: nil,
            background: KeyboardTheme.specialKeyBackground,
            foreground: KeyboardTheme.keyText,
            font: UIFont.systemFont(ofSize: 13, weight: .bold),
            imagePlacement: .leading,
            leadingInset: 6,
            trailingInset: 6
        )
        targetButton.configuration?.image = circularFlagImage(for: targetID)
        targetButton.configuration?.imagePadding = 3
        sourceButton.menu = makeLanguageMenu(selectedID: sourceID, title: "الترجمة من", isSource: true)
        targetButton.menu = makeLanguageMenu(selectedID: targetID, title: "الترجمة إلى", isSource: false)
        sourceButton.accessibilityLabel = "لغة المصدر: \(longTitle(sourceID))"
        targetButton.accessibilityLabel = "لغة الهدف: \(longTitle(targetID))"
        sourceButton.accessibilityHint = "يعرض لغات المصدر المتاحة"
        targetButton.accessibilityHint = "يعرض لغات الهدف المتاحة"
    }

    /// Replaces the Translate icon with a spinner while a request runs.
    func setTranslating(_ translating: Bool) {
        translateButton.configuration?.showsActivityIndicator = translating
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
            title: nil,
            systemImage: "character.bubble.fill",
            background: KeyboardTheme.translateGreen,
            foreground: KeyboardTheme.accentText,
            font: UIFont.systemFont(ofSize: 13, weight: .semibold),
            leadingInset: 8,
            trailingInset: 8
        )
        translateButton.accessibilityLabel = "ترجمة"
        translateButton.accessibilityHint = "يترجم النص قبل المؤشر ويستبدله، أو يترجم نص الحافظة المحدد"

        let buttons = [sourceButton, swapButton, targetButton, translateButton]
        for button in buttons {
            button.translatesAutoresizingMaskIntoConstraints = false
        }
        let spacer = UIView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        for button in [sourceButton, swapButton, targetButton] {
            stack.addArrangedSubview(button)
        }
        stack.addArrangedSubview(spacer)
        stack.addArrangedSubview(translateButton)

        for button in buttons {
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
        }

        swapButton.addTarget(self, action: #selector(swapTapped), for: .touchUpInside)
        translateButton.addTarget(self, action: #selector(translateTapped), for: .touchUpInside)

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
        let actions = availableLanguageIDs.map { languageID -> UIAction in
            let state: UIMenuElement.State = languageID == selectedID ? .on : .off
            return UIAction(
                title: longTitle(languageID),
                image: circularFlagImage(for: languageID),
                state: state
            ) { [weak self] _ in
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
        default: return String(languageID.prefix(2)).uppercased()
        }
    }

    private func longTitle(_ languageID: String) -> String {
        TranslationLanguage.language(for: languageID)?.arabicName ?? languageID
    }

    /// Round flag image used by the language pills and their menus. FlagKit
    /// assets are rectangular, so the center square is cropped and clipped to
    /// a circle here.
    private func circularFlagImage(for languageID: String, size: CGFloat = 16) -> UIImage? {
        guard let assetName = TranslationLanguage.language(for: languageID)?.flagAssetName,
              let flag = UIImage(named: assetName) else {
            return nil
        }
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        let image = renderer.image { _ in
            UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: size, height: size)).addClip()
            let aspect = flag.size.width / max(flag.size.height, 1)
            var drawRect = CGRect(x: 0, y: 0, width: size, height: size)
            if aspect > 1 {
                drawRect.size.width = size * aspect
                drawRect.origin.x = -(drawRect.size.width - size) / 2
            } else if aspect < 1 {
                drawRect.size.height = size / aspect
                drawRect.origin.y = -(drawRect.size.height - size) / 2
            }
            flag.draw(in: drawRect)
        }
        return image.withRenderingMode(.alwaysOriginal)
    }

    // MARK: Actions

    @objc private func swapTapped() {
        delegate?.toolbarDidTapSwap()
    }

    @objc private func translateTapped() {
        delegate?.toolbarDidTapTranslate()
    }
}
