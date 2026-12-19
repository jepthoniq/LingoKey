import UIKit

/// Speech bubble with a tail that points at the translation key in the bottom
/// row. It shows the translated text and a footer with the languages, the
/// engine, and a close button. Display-only: it never inserts or copies text.
final class TranslationBubbleView: UIView {
    var onClose: (() -> Void)?
    var tailX: CGFloat = 0 {
        didSet { setNeedsLayout() }
    }

    private let bubbleView = UIView()
    private let textScrollView = UIScrollView()
    private let textLabel = UILabel()
    private let footerLabel = UILabel()
    private let iconView = UIImageView()
    private let closeButton = UIButton(type: .system)
    private let footerStack = UIStackView()
    private let contentStack = UIStackView()
    private let tailLayer = CAShapeLayer()
    private let tailHeight: CGFloat = 8

    private(set) var hasContent = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isHidden = true

        bubbleView.backgroundColor = KeyboardTheme.panelBackground
        bubbleView.layer.cornerRadius = 12
        bubbleView.layer.cornerCurve = .continuous
        bubbleView.layer.shadowColor = UIColor.black.cgColor
        bubbleView.layer.shadowOpacity = 0.2
        bubbleView.layer.shadowRadius = 8
        bubbleView.layer.shadowOffset = CGSize(width: 0, height: 2)
        addSubview(bubbleView)

        layer.addSublayer(tailLayer)

        textLabel.translatesAutoresizingMaskIntoConstraints = false
        textLabel.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        textLabel.textColor = KeyboardTheme.keyText
        textLabel.numberOfLines = 0
        textLabel.lineBreakMode = .byWordWrapping
        textLabel.textAlignment = .natural
        textLabel.setContentCompressionResistancePriority(.required, for: .vertical)

        textScrollView.translatesAutoresizingMaskIntoConstraints = false
        textScrollView.backgroundColor = .clear
        textScrollView.showsVerticalScrollIndicator = true
        textScrollView.showsHorizontalScrollIndicator = false
        textScrollView.alwaysBounceVertical = false
        textScrollView.contentInsetAdjustmentBehavior = .never
        textScrollView.setContentHuggingPriority(.defaultLow, for: .vertical)
        textScrollView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        textScrollView.addSubview(textLabel)
        NSLayoutConstraint.activate([
            textLabel.leadingAnchor.constraint(equalTo: textScrollView.contentLayoutGuide.leadingAnchor),
            textLabel.trailingAnchor.constraint(equalTo: textScrollView.contentLayoutGuide.trailingAnchor),
            textLabel.topAnchor.constraint(equalTo: textScrollView.contentLayoutGuide.topAnchor),
            textLabel.bottomAnchor.constraint(equalTo: textScrollView.contentLayoutGuide.bottomAnchor),
            textLabel.widthAnchor.constraint(equalTo: textScrollView.frameLayoutGuide.widthAnchor)
        ])

        footerLabel.font = UIFont.systemFont(ofSize: 10, weight: .regular)
        footerLabel.textColor = KeyboardTheme.secondaryText
        footerLabel.lineBreakMode = .byTruncatingTail
        footerLabel.textAlignment = .natural
        footerLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        iconView.contentMode = .scaleAspectFit
        iconView.setContentHuggingPriority(.required, for: .horizontal)
        iconView.setContentCompressionResistancePriority(.required, for: .horizontal)
        iconView.widthAnchor.constraint(equalToConstant: 12).isActive = true

        var closeConfiguration = UIButton.Configuration.plain()
        closeConfiguration.image = UIImage(
            systemName: "xmark",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .bold)
        )
        closeConfiguration.baseForegroundColor = KeyboardTheme.secondaryText
        closeConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: 4, bottom: 2, trailing: 0)
        closeButton.configuration = closeConfiguration
        closeButton.accessibilityLabel = "إغلاق الترجمة"
        closeButton.setContentHuggingPriority(.required, for: .horizontal)
        closeButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        footerStack.axis = .horizontal
        footerStack.alignment = .center
        footerStack.spacing = 4
        [iconView, footerLabel, spacer, closeButton].forEach { footerStack.addArrangedSubview($0) }

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 3
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        [textScrollView, footerStack].forEach { contentStack.addArrangedSubview($0) }
        bubbleView.addSubview(contentStack)
        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: bubbleView.leadingAnchor, constant: 10),
            contentStack.trailingAnchor.constraint(equalTo: bubbleView.trailingAnchor, constant: -8),
            contentStack.topAnchor.constraint(equalTo: bubbleView.topAnchor, constant: 8),
            contentStack.bottomAnchor.constraint(equalTo: bubbleView.bottomAnchor, constant: -7)
        ])

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: TranslationBubbleView, _) in
            view.setNeedsLayout()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("TranslationBubbleView is created in code")
    }

    func configure(text: String, footer: String, isError: Bool = false) {
        hasContent = true
        textLabel.text = text
        textLabel.textColor = isError ? KeyboardTheme.errorText : KeyboardTheme.keyText
        footerLabel.text = footer
        iconView.image = UIImage(
            systemName: isError ? "exclamationmark.triangle.fill" : "character.bubble.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .semibold)
        )
        iconView.tintColor = isError ? KeyboardTheme.errorText : KeyboardTheme.accent
        textScrollView.setContentOffset(.zero, animated: false)
        accessibilityLabel = isError ? "تعذّرت الترجمة. \(text)" : "الترجمة: \(text). \(footer)"
        setNeedsLayout()
    }

    func clearContent() {
        hasContent = false
        textLabel.text = nil
        footerLabel.text = nil
        textScrollView.setContentOffset(.zero, animated: false)
        accessibilityLabel = nil
        isHidden = true
    }

    /// Full height needed to show the complete translation without truncating
    /// any line. The keyboard clamps the bubble to the available space and the
    /// scroll view inside the bubble keeps longer text fully readable.
    func preferredHeight(forWidth width: CGFloat) -> CGFloat {
        let contentWidth = max(width - 18, 40)
        textLabel.preferredMaxLayoutWidth = contentWidth
        let textHeight = textLabel.sizeThatFits(
            CGSize(width: contentWidth, height: .greatestFiniteMagnitude)
        ).height
        return ceil(textHeight) + 3 + 18 + 8 + 7 + tailHeight
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let bubbleHeight = max(bounds.height - tailHeight, 0)
        bubbleView.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bubbleHeight)
        bubbleView.layer.shadowPath = UIBezierPath(
            roundedRect: bubbleView.bounds,
            cornerRadius: bubbleView.layer.cornerRadius
        ).cgPath

        let x = min(max(tailX, 16), bounds.width - 16)
        let path = UIBezierPath()
        path.move(to: CGPoint(x: x - 8, y: bubbleHeight - 1))
        path.addLine(to: CGPoint(x: x + 8, y: bubbleHeight - 1))
        path.addLine(to: CGPoint(x: x, y: bounds.height))
        path.close()
        tailLayer.path = path.cgPath
        tailLayer.fillColor = KeyboardTheme.panelBackground
            .resolvedColor(with: traitCollection)
            .cgColor
    }

    @objc private func closeTapped() {
        onClose?()
    }
}
