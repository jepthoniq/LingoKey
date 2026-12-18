import UIKit

/// A single keyboard key. Styling and iconography live here; behavior is wired
/// by `KeyboardView` through standard UIControl events.
final class KeyboardKeyButton: UIButton {
    let spec: KeySpec
    private let normalBackground: UIColor
    private let highlightedBackground: UIColor
    private let spinner = UIActivityIndicatorView(style: .medium)
    private(set) var lastTouchEvent: UIEvent?

    /// `symbolOverride` lets the keyboard show shift vs caps lock without
    /// changing the pure layout data.
    init(spec: KeySpec, symbolOverride: String? = nil, isActive: Bool = false) {
        self.spec = spec

        let isCharacter: Bool
        if case .character = spec.kind {
            isCharacter = true
        } else {
            isCharacter = false
        }

        let baseBackground: UIColor
        let pressedBackground: UIColor
        if isActive {
            baseBackground = KeyboardTheme.accent
            pressedBackground = KeyboardTheme.accentPressed
        } else if spec.kind == .returnKey {
            baseBackground = KeyboardTheme.accent.withAlphaComponent(0.18)
            pressedBackground = KeyboardTheme.accent.withAlphaComponent(0.32)
        } else if isCharacter {
            baseBackground = KeyboardTheme.keyBackground
            pressedBackground = KeyboardTheme.keyPressed
        } else if spec.kind == .space {
            baseBackground = KeyboardTheme.keyBackground
            pressedBackground = KeyboardTheme.keyPressed
        } else {
            baseBackground = KeyboardTheme.specialKeyBackground
            pressedBackground = KeyboardTheme.specialKeyPressed
        }
        self.normalBackground = baseBackground
        self.highlightedBackground = pressedBackground

        super.init(frame: .zero)

        translatesAutoresizingMaskIntoConstraints = false
        accessibilityTraits.insert(.keyboardKey)
        layer.cornerRadius = 6
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.16
        layer.shadowRadius = 0
        layer.shadowOffset = CGSize(width: 0, height: 1)
        clipsToBounds = false
        titleLabel?.adjustsFontSizeToFitWidth = true
        titleLabel?.minimumScaleFactor = 0.55
        titleLabel?.lineBreakMode = .byClipping
        titleLabel?.textAlignment = .center
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        configureContent(symbolOverride: symbolOverride, isActive: isActive)
        backgroundColor = baseBackground

        spinner.color = KeyboardTheme.secondaryText
        spinner.hidesWhenStopped = true
        spinner.isUserInteractionEnabled = false
        spinner.translatesAutoresizingMaskIntoConstraints = false
        addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        addTarget(self, action: #selector(handleHighlight), for: [.touchDown, .touchDragEnter])
        addTarget(self, action: #selector(handleUnhighlight), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("KeyboardKeyButton is created in code")
    }

    override var isHighlighted: Bool {
        didSet {
            backgroundColor = isHighlighted ? highlightedBackground : normalBackground
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        lastTouchEvent = event
        super.touchesBegan(touches, with: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let event { lastTouchEvent = event }
        super.touchesEnded(touches, with: event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let event { lastTouchEvent = event }
        super.touchesCancelled(touches, with: event)
    }

    @objc private func handleHighlight() {
        isHighlighted = true
    }

    @objc private func handleUnhighlight() {
        isHighlighted = false
    }

    /// Shows a spinner on the translation-bubble key while a clipboard
    /// translation is running.
    func setTranslationLoading(_ loading: Bool) {
        guard case .translationBubble = spec.kind else { return }
        if loading {
            imageView?.isHidden = true
            spinner.startAnimating()
        } else {
            spinner.stopAnimating()
            imageView?.isHidden = false
        }
    }

    // MARK: Content

    private func configureContent(symbolOverride: String?, isActive: Bool) {
        let foreground = isActive ? KeyboardTheme.accentText : KeyboardTheme.keyText
        setTitleColor(foreground, for: .normal)
        tintColor = foreground
        setTitleColor(foreground.withAlphaComponent(0.5), for: .disabled)

        let symbolConfiguration = UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)

        switch spec.kind {
        case .character:
            setImage(nil, for: .normal)
            let title = spec.label
            setTitle(title, for: .normal)
            if title == "◌" || title.count > 1 && title.unicodeScalars.contains(where: { (0x064B...0x065F).contains($0.value) }) {
                titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .regular)
            } else if title.count > 1 {
                titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .regular)
            } else {
                titleLabel?.font = UIFont.systemFont(ofSize: 22, weight: .regular)
            }
            accessibilityLabel = spec.label
        case .shift:
            setTitle(nil, for: .normal)
            let name = symbolOverride ?? "shift.fill"
            setImage(UIImage(systemName: name, withConfiguration: symbolConfiguration), for: .normal)
            accessibilityLabel = name == "capslock.fill" ? "قفل الأحرف الكبيرة مفعّل" : (isActive ? "Shift مفعّل" : "Shift")
        case .backspace:
            setTitle(nil, for: .normal)
            setImage(UIImage(systemName: "delete.left", withConfiguration: symbolConfiguration), for: .normal)
            accessibilityLabel = "حذف"
        case .globe:
            setTitle(nil, for: .normal)
            setImage(UIImage(systemName: "globe", withConfiguration: symbolConfiguration), for: .normal)
            accessibilityLabel = "لوحة المفاتيح التالية"
        case .modeSwitch:
            setImage(nil, for: .normal)
            setTitle(spec.label, for: .normal)
            titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
            switch spec.label {
            case "ABC":
                accessibilityLabel = "الحروف"
            case "#+=":
                accessibilityLabel = "الرموز"
            default:
                accessibilityLabel = "الأرقام"
            }
        case .layoutSwitch:
            setImage(nil, for: .normal)
            setTitle(spec.label, for: .normal)
            titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
            accessibilityLabel = "تبديل لغة الكتابة"
        case .diacritics:
            setImage(nil, for: .normal)
            setTitle("◌", for: .normal)
            titleLabel?.font = UIFont.systemFont(ofSize: 20, weight: .regular)
            accessibilityLabel = "الحركات والهمزات"
        case .translationBubble:
            setTitle(nil, for: .normal)
            setImage(
                UIImage(systemName: "text.bubble", withConfiguration: symbolConfiguration),
                for: .normal
            )
            accessibilityLabel = "عرض الترجمة"
        case .space:
            setImage(nil, for: .normal)
            setTitle(nil, for: .normal)
            accessibilityLabel = "مسافة"
        case .returnKey:
            if let returnImage = UIImage(systemName: "return", withConfiguration: symbolConfiguration) {
                setTitle(nil, for: .normal)
                setImage(returnImage, for: .normal)
            } else {
                setImage(nil, for: .normal)
                setTitle("return", for: .normal)
                titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .medium)
            }
            accessibilityLabel = "إرجاع"
        }
    }
}
