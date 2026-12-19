import UIKit

/// Speech bubble with a tail that points at the translation key in the bottom
/// row. It shows the translated text and a small close button. Display-only:
/// it never inserts or copies text.
final class TranslationBubbleView: UIView {
    var onClose: (() -> Void)?
    var tailX: CGFloat = 0 {
        didSet { setNeedsLayout() }
    }

    private let bubbleView = UIView()
    private let textScrollView = UIScrollView()
    private let textLabel = UILabel()
    private let closeButton = UIButton(type: .system)
    private let closeRow = UIStackView()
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

        var closeConfiguration = UIButton.Configuration.plain()
        closeConfiguration.image = UIImage(
            systemName: "xmark",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .bold)
        )
        closeConfiguration.baseForegroundColor = KeyboardTheme.secondaryText
        closeConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 1, leading: 4, bottom: 1, trailing: 0)
        closeButton.configuration = closeConfiguration
        closeButton.accessibilityLabel = "إغلاق الترجمة"
        closeButton.setContentHuggingPriority(.required, for: .horizontal)
        closeButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        closeRow.axis = .horizontal
        closeRow.alignment = .center
        closeRow.spacing = 4
        [spacer, closeButton].forEach { closeRow.addArrangedSubview($0) }

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 2
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        [textScrollView, closeRow].forEach { contentStack.addArrangedSubview($0) }
        bubbleView.addSubview(contentStack)
        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: bubbleView.leadingAnchor, constant: 10),
            contentStack.trailingAnchor.constraint(equalTo: bubbleView.trailingAnchor, constant: -8),
            contentStack.topAnchor.constraint(equalTo: bubbleView.topAnchor, constant: 7),
            contentStack.bottomAnchor.constraint(equalTo: bubbleView.bottomAnchor, constant: -6)
        ])

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: TranslationBubbleView, _) in
            view.setNeedsLayout()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("TranslationBubbleView is created in code")
    }

    func configure(text: String, isError: Bool = false) {
        hasContent = true
        textLabel.text = text
        textLabel.textColor = isError ? KeyboardTheme.errorText : KeyboardTheme.keyText
        textScrollView.setContentOffset(.zero, animated: false)
        accessibilityLabel = isError ? "تعذّرت الترجمة. \(text)" : "الترجمة: \(text)"
        setNeedsLayout()
    }

    func clearContent() {
        hasContent = false
        textLabel.text = nil
        textScrollView.setContentOffset(.zero, animated: false)
        accessibilityLabel = nil
        isHidden = true
    }

    /// Width that hugs short translations and grows up to `maxWidth`.
    func preferredWidth(maxWidth: CGFloat) -> CGFloat {
        let textWidth = ceil(textLabel.intrinsicContentSize.width) + 18
        return min(maxWidth, max(textWidth, 120))
    }

    /// Full height needed to show the complete translation without truncating
    /// any line, plus the close row. The keyboard clamps the bubble to the
    /// available space and the scroll view inside keeps longer text readable.
    func preferredHeight(forWidth width: CGFloat) -> CGFloat {
        let contentWidth = max(width - 18, 40)
        textLabel.preferredMaxLayoutWidth = contentWidth
        let textHeight = textLabel.sizeThatFits(
            CGSize(width: contentWidth, height: .greatestFiniteMagnitude)
        ).height
        let closeHeight = closeButton.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height
        return ceil(textHeight) + 2 + ceil(closeHeight) + 7 + 6 + tailHeight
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
