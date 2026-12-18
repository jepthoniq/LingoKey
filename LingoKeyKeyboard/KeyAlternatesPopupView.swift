import UIKit

/// Small popup shown above a key while it is long-pressed. It is display-only:
/// the long-press gesture on the key keeps tracking the finger, and the
/// keyboard inserts whichever alternate is highlighted on release.
final class KeyAlternatesPopupView: UIView {
    private let stack = UIStackView()
    private var buttons: [UIButton] = []
    private(set) var characters: [String] = []
    private(set) var selectedIndex = 0

    private let itemWidth: CGFloat = 40
    private let horizontalInset: CGFloat = 6
    private let verticalInset: CGFloat = 4

    var preferredWidth: CGFloat {
        CGFloat(characters.count) * itemWidth + horizontalInset * 2
    }

    var selectedCharacter: String? {
        guard characters.indices.contains(selectedIndex) else { return nil }
        return characters[selectedIndex]
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = KeyboardTheme.panelBackground
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.22
        layer.shadowRadius = 6
        layer.shadowOffset = CGSize(width: 0, height: 2)

        stack.axis = .horizontal
        stack.alignment = .fill
        stack.distribution = .fillEqually
        stack.spacing = 0
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: verticalInset),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -verticalInset),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: horizontalInset),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -horizontalInset)
        ])
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("KeyAlternatesPopupView is created in code")
    }

    func configure(characters: [String], selected: Int) {
        self.characters = characters
        selectedIndex = min(max(selected, 0), max(characters.count - 1, 0))

        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        buttons = characters.map { character in
            let button = UIButton(type: .system)
            button.setTitle(character, for: .normal)
            button.titleLabel?.font = UIFont.systemFont(ofSize: 20, weight: .regular)
            button.layer.cornerRadius = 7
            button.layer.cornerCurve = .continuous
            button.isUserInteractionEnabled = false
            button.accessibilityLabel = character
            return button
        }
        buttons.forEach(stack.addArrangedSubview)
        updateHighlight()
    }

    func highlight(index: Int) {
        guard !buttons.isEmpty else { return }
        selectedIndex = min(max(index, 0), buttons.count - 1)
        updateHighlight()
    }

    /// Nearest alternate to a point in this view's coordinate space. Used
    /// while the finger slides so selection never jumps to nil.
    func index(at point: CGPoint) -> Int? {
        guard !buttons.isEmpty else { return nil }
        layoutIfNeeded()
        let pointInStack = convert(point, to: stack)
        let first = buttons[0].frame.midX
        let last = buttons[buttons.count - 1].frame.midX
        let clampedX = min(max(pointInStack.x, first), last)
        return buttons.enumerated().min {
            abs($0.element.frame.midX - clampedX) < abs($1.element.frame.midX - clampedX)
        }?.offset
    }

    private func updateHighlight() {
        for (index, button) in buttons.enumerated() {
            let isSelected = index == selectedIndex
            button.backgroundColor = isSelected ? KeyboardTheme.accent : .clear
            button.setTitleColor(
                isSelected ? KeyboardTheme.accentText : KeyboardTheme.keyText,
                for: .normal
            )
        }
    }
}
