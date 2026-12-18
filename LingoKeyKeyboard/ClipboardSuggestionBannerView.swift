import UIKit

/// Display-only bubble shown when copied text has been translated
/// automatically. It shows the translated text and a small footer with the
/// source/target languages, the engine, and a close button. It never inserts or
/// copies anything by itself.
final class ClipboardSuggestionBannerView: UIView {
    var onDismiss: (() -> Void)?

    private let textLabel = UILabel()
    private let footerLabel = UILabel()
    private let iconView = UIImageView()
    private let dismissButton = UIButton(type: .system)
    private let footerStack = UIStackView()
    private let contentStack = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ClipboardSuggestionBannerView is created in code")
    }

    func configure(text: String, footer: String, isError: Bool = false) {
        textLabel.text = text
        textLabel.textColor = isError ? KeyboardTheme.errorText : KeyboardTheme.keyText
        footerLabel.text = footer
        iconView.image = UIImage(
            systemName: isError ? "exclamationmark.triangle.fill" : "character.bubble.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .semibold)
        )
        iconView.tintColor = isError ? KeyboardTheme.errorText : KeyboardTheme.accent
        accessibilityLabel = isError ? "تعذّرت الترجمة. \(text)" : "الترجمة: \(text). \(footer)"
    }

    private func setup() {
        backgroundColor = KeyboardTheme.bannerBackground
        translatesAutoresizingMaskIntoConstraints = false

        textLabel.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        textLabel.textColor = KeyboardTheme.keyText
        textLabel.numberOfLines = 2
        textLabel.lineBreakMode = .byTruncatingTail
        textLabel.textAlignment = .natural
        textLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        footerLabel.font = UIFont.systemFont(ofSize: 10, weight: .regular)
        footerLabel.textColor = KeyboardTheme.secondaryText
        footerLabel.lineBreakMode = .byTruncatingTail
        footerLabel.textAlignment = .natural
        footerLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        iconView.contentMode = .scaleAspectFit
        iconView.setContentHuggingPriority(.required, for: .horizontal)
        iconView.setContentCompressionResistancePriority(.required, for: .horizontal)
        iconView.widthAnchor.constraint(equalToConstant: 12).isActive = true

        var dismissConfiguration = UIButton.Configuration.plain()
        dismissConfiguration.image = UIImage(
            systemName: "xmark",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .bold)
        )
        dismissConfiguration.baseForegroundColor = KeyboardTheme.secondaryText
        dismissConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4)
        dismissButton.configuration = dismissConfiguration
        dismissButton.accessibilityLabel = "إغلاق الترجمة"
        dismissButton.setContentHuggingPriority(.required, for: .horizontal)
        dismissButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        dismissButton.addTarget(self, action: #selector(dismissTapped), for: .touchUpInside)

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        footerStack.axis = .horizontal
        footerStack.alignment = .center
        footerStack.spacing = 4
        [iconView, footerLabel, spacer, dismissButton].forEach { footerStack.addArrangedSubview($0) }

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 1
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        [textLabel, footerStack].forEach { contentStack.addArrangedSubview($0) }
        addSubview(contentStack)

        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            contentStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            contentStack.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            contentStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4)
        ])
    }

    @objc private func dismissTapped() {
        onDismiss?()
    }
}
