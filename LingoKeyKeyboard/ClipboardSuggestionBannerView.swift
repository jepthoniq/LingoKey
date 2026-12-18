import UIKit

/// Compact, opt-in suggestion shown after the keyboard becomes active and the
/// clipboard policy accepts the copied text. It never displays clipboard
/// contents and never acts until the user taps a button.
final class ClipboardSuggestionBannerView: UIView {
    var onTranslate: (() -> Void)?
    var onDismiss: (() -> Void)?

    private let titleLabel = UILabel()
    private let translateButton = UIButton(type: .system)
    private let dismissButton = UIButton(type: .system)
    private let stack = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ClipboardSuggestionBannerView is created in code")
    }

    private func setup() {
        backgroundColor = KeyboardTheme.bannerBackground
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.text = "Translate copied text?"
        titleLabel.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = KeyboardTheme.keyText
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        var translateConfiguration = UIButton.Configuration.plain()
        translateConfiguration.title = "Translate"
        translateConfiguration.baseForegroundColor = KeyboardTheme.accent
        translateConfiguration.background.backgroundColor = KeyboardTheme.accent.withAlphaComponent(0.15)
        translateConfiguration.background.cornerRadius = 6
        translateConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 9, bottom: 4, trailing: 9)
        translateConfiguration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = UIFont.systemFont(ofSize: 12, weight: .bold)
            return outgoing
        }
        translateButton.configuration = translateConfiguration
        translateButton.accessibilityLabel = "Translate copied text"
        translateButton.accessibilityHint = "Translates the copied text. Nothing is inserted until you choose Insert"
        translateButton.setContentHuggingPriority(.required, for: .horizontal)
        translateButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        translateButton.addTarget(self, action: #selector(translateTapped), for: .touchUpInside)

        var dismissConfiguration = UIButton.Configuration.plain()
        dismissConfiguration.image = UIImage(
            systemName: "xmark",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .bold)
        )
        dismissConfiguration.baseForegroundColor = KeyboardTheme.secondaryText
        dismissConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)
        dismissButton.configuration = dismissConfiguration
        dismissButton.accessibilityLabel = "Dismiss suggestion"
        dismissButton.setContentHuggingPriority(.required, for: .horizontal)
        dismissButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        dismissButton.addTarget(self, action: #selector(dismissTapped), for: .touchUpInside)

        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(translateButton)
        stack.addArrangedSubview(dismissButton)
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @objc private func translateTapped() {
        onTranslate?()
    }

    @objc private func dismissTapped() {
        onDismiss?()
    }
}
