import UIKit

// MARK: - Items

/// A language row shown in the keyboard's wheel picker. `symbolName` is used
/// for "auto-detect", which has no country flag.
struct KeyboardLanguagePickerItem: Equatable {
    static let autoID = "auto"

    let id: String
    let title: String
    let flagAssetName: String?
    let symbolName: String?
}

// MARK: - Row

/// One row inside a wheel column: a round flag badge and the language name.
/// The badge sits on the side facing the middle gap (leading for the source
/// wheel on the right, trailing for the target wheel on the left) and the
/// badge + name group is centered inside the row.
final class KeyboardWheelRowView: UIControl {
    let index: Int

    private let iconContainer = UIView()
    private let iconView = UIImageView()
    private let nameLabel = UILabel()
    private let groupView = UIView()
    private var hasSelectedLook: Bool?

    init(index: Int, item: KeyboardLanguagePickerItem, iconPlacement: KeyboardWheelColumnView.IconPlacement) {
        self.index = index
        super.init(frame: .zero)
        configure(item: item, iconPlacement: iconPlacement)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("KeyboardWheelRowView is created in code")
    }

    private func configure(item: KeyboardLanguagePickerItem, iconPlacement: KeyboardWheelColumnView.IconPlacement) {
        // The picker is authored left-to-right on purpose: the two wheels keep
        // their physical sides whatever the system language is.
        semanticContentAttribute = .forceLeftToRight
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityLabel = item.title
        accessibilityHint = "اختر اللغة"
        accessibilityTraits = .button

        iconContainer.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.isUserInteractionEnabled = false
        iconContainer.clipsToBounds = true
        iconContainer.layer.cornerRadius = 11
        iconContainer.layer.cornerCurve = .continuous
        iconContainer.backgroundColor = KeyboardTheme.pickerControlBackground

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.isUserInteractionEnabled = false
        if let flagAssetName = item.flagAssetName, let flag = UIImage(named: flagAssetName) {
            iconView.image = flag
            iconView.contentMode = .scaleAspectFill
        } else if let symbolName = item.symbolName {
            iconView.image = UIImage(
                systemName: symbolName,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
            )
            iconView.contentMode = .center
            iconView.tintColor = KeyboardTheme.keyText
        }
        iconContainer.addSubview(iconView)

        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.text = item.title
        nameLabel.font = UIFont.systemFont(ofSize: 16, weight: .regular)
        nameLabel.textColor = KeyboardTheme.keyText
        nameLabel.textAlignment = .center
        nameLabel.numberOfLines = 1
        nameLabel.adjustsFontSizeToFitWidth = true
        nameLabel.minimumScaleFactor = 0.7
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        nameLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        groupView.translatesAutoresizingMaskIntoConstraints = false
        groupView.isUserInteractionEnabled = false
        addSubview(groupView)
        groupView.addSubview(iconContainer)
        groupView.addSubview(nameLabel)

        var constraints: [NSLayoutConstraint] = [
            groupView.centerXAnchor.constraint(equalTo: centerXAnchor),
            groupView.centerYAnchor.constraint(equalTo: centerYAnchor),
            groupView.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 8),
            groupView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8),

            iconContainer.widthAnchor.constraint(equalToConstant: 22),
            iconContainer.heightAnchor.constraint(equalToConstant: 22),
            iconContainer.centerYAnchor.constraint(equalTo: groupView.centerYAnchor),
            iconView.leadingAnchor.constraint(equalTo: iconContainer.leadingAnchor),
            iconView.trailingAnchor.constraint(equalTo: iconContainer.trailingAnchor),
            iconView.topAnchor.constraint(equalTo: iconContainer.topAnchor),
            iconView.bottomAnchor.constraint(equalTo: iconContainer.bottomAnchor),

            groupView.topAnchor.constraint(equalTo: iconContainer.topAnchor),
            groupView.bottomAnchor.constraint(equalTo: iconContainer.bottomAnchor),
            nameLabel.centerYAnchor.constraint(equalTo: groupView.centerYAnchor)
        ]
        switch iconPlacement {
        case .leading:
            constraints += [
                iconContainer.leadingAnchor.constraint(equalTo: groupView.leadingAnchor),
                nameLabel.leadingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: 6),
                nameLabel.trailingAnchor.constraint(equalTo: groupView.trailingAnchor)
            ]
        case .trailing:
            constraints += [
                iconContainer.trailingAnchor.constraint(equalTo: groupView.trailingAnchor),
                nameLabel.trailingAnchor.constraint(equalTo: iconContainer.leadingAnchor, constant: -6),
                nameLabel.leadingAnchor.constraint(equalTo: groupView.leadingAnchor)
            ]
        }
        NSLayoutConstraint.activate(constraints)
    }

    func apply(selected: Bool, rowAlpha: CGFloat) {
        if hasSelectedLook != selected {
            hasSelectedLook = selected
            nameLabel.font = UIFont.systemFont(ofSize: 16, weight: selected ? .bold : .regular)
            accessibilityTraits = selected ? [.button, .selected] : .button
        }
        let clampedAlpha = min(max(rowAlpha, 0), 1)
        if abs(alpha - clampedAlpha) > 0.005 {
            alpha = clampedAlpha
        }
    }
}

// MARK: - Wheel column

/// One vertical wheel: a fixed center highlight pill with a snapping scroll
/// view of flag + language rows on top. The rows live in a plain stack view so
/// their content is laid out by Auto Layout instead of manual frame math.
final class KeyboardWheelColumnView: UIView, UIScrollViewDelegate {
    enum IconPlacement {
        case leading
        case trailing
    }

    var onSelect: ((Int) -> Void)?

    private(set) var items: [KeyboardLanguagePickerItem] = []
    private(set) var selectedIndex = 0

    private let scrollContainer = UIView()
    private let scrollView = UIScrollView()
    private let stackView = UIStackView()
    private let highlightPill = UIView()
    private let gradientMask = CAGradientLayer()
    private let iconPlacement: IconPlacement
    private let rowHeight: CGFloat = 34

    private var rowViews: [KeyboardWheelRowView] = []
    private var pendingInitialIndex: Int?
    private var offsetRetryCount = 0
    private var lastReportedIndex = 0
    private var lastLayoutSize: CGSize = .zero

    init(iconPlacement: IconPlacement) {
        self.iconPlacement = iconPlacement
        super.init(frame: .zero)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("KeyboardWheelColumnView is created in code")
    }

    private func setup() {
        clipsToBounds = true
        semanticContentAttribute = .forceLeftToRight
        backgroundColor = .clear

        highlightPill.isUserInteractionEnabled = false
        highlightPill.backgroundColor = KeyboardTheme.pickerRowHighlight
        highlightPill.layer.cornerRadius = 10
        highlightPill.layer.cornerCurve = .continuous
        addSubview(highlightPill)

        // The scroll view sits inside a non-scrolling container so the edge
        // fade mask stays pinned while the rows move underneath it.
        scrollContainer.translatesAutoresizingMaskIntoConstraints = false
        scrollContainer.backgroundColor = .clear
        scrollContainer.clipsToBounds = true
        scrollContainer.semanticContentAttribute = .forceLeftToRight
        addSubview(scrollContainer)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.backgroundColor = .clear
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.decelerationRate = .fast
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.semanticContentAttribute = .forceLeftToRight
        scrollView.delegate = self
        scrollContainer.addSubview(scrollView)

        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.axis = .vertical
        stackView.alignment = .fill
        stackView.distribution = .fill
        stackView.spacing = 0
        stackView.semanticContentAttribute = .forceLeftToRight
        scrollView.addSubview(stackView)

        NSLayoutConstraint.activate([
            highlightPill.leadingAnchor.constraint(equalTo: leadingAnchor),
            highlightPill.trailingAnchor.constraint(equalTo: trailingAnchor),
            highlightPill.centerYAnchor.constraint(equalTo: centerYAnchor),
            highlightPill.heightAnchor.constraint(equalToConstant: rowHeight),

            scrollContainer.topAnchor.constraint(equalTo: topAnchor),
            scrollContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollContainer.bottomAnchor.constraint(equalTo: bottomAnchor),

            scrollView.topAnchor.constraint(equalTo: scrollContainer.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: scrollContainer.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: scrollContainer.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: scrollContainer.bottomAnchor),

            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            stackView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            stackView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])

        gradientMask.colors = [
            UIColor.clear.cgColor,
            UIColor.black.cgColor,
            UIColor.black.cgColor,
            UIColor.clear.cgColor
        ]
        gradientMask.locations = [0.0, 0.22, 0.78, 1.0]
        gradientMask.startPoint = CGPoint(x: 0.5, y: 0.0)
        gradientMask.endPoint = CGPoint(x: 0.5, y: 1.0)
        scrollContainer.layer.mask = gradientMask
    }

    // MARK: Configuration

    func setItems(_ items: [KeyboardLanguagePickerItem], selectedIndex: Int) {
        self.items = items
        let clamped = items.isEmpty ? 0 : min(max(selectedIndex, 0), items.count - 1)
        self.selectedIndex = clamped
        lastReportedIndex = clamped
        pendingInitialIndex = clamped
        offsetRetryCount = 0

        for row in rowViews {
            stackView.removeArrangedSubview(row)
            row.removeFromSuperview()
        }
        rowViews = items.enumerated().map { index, item in
            let row = KeyboardWheelRowView(index: index, item: item, iconPlacement: iconPlacement)
            row.translatesAutoresizingMaskIntoConstraints = false
            row.addTarget(self, action: #selector(rowTapped(_:)), for: .touchUpInside)
            stackView.addArrangedSubview(row)
            row.heightAnchor.constraint(equalToConstant: rowHeight).isActive = true
            return row
        }
        setNeedsLayout()
    }

    /// Programmatic selection (swap or collision adjustment). It deliberately
    /// does not fire `onSelect`, so the owner's pending state stays in charge.
    func selectRow(_ index: Int, animated: Bool) {
        guard !items.isEmpty else { return }
        let clamped = min(max(index, 0), items.count - 1)
        selectedIndex = clamped
        lastReportedIndex = clamped
        applyOffset(for: clamped, animated: animated)
    }

    // MARK: Layout

    private var centeringInset: CGFloat {
        max((bounds.height - rowHeight) / 2, 0)
    }

    private func targetOffset(for index: Int) -> CGFloat {
        CGFloat(index) * rowHeight - centeringInset
    }

    private func applyOffset(for index: Int, animated: Bool) {
        let target = CGPoint(x: 0, y: targetOffset(for: index))
        scrollView.setContentOffset(target, animated: animated)
        if !animated {
            updateRowStyles()
        }
    }

    private func nearestIndex(forContentOffsetY y: CGFloat) -> Int {
        guard !items.isEmpty else { return 0 }
        let raw = ((y + centeringInset) / rowHeight).rounded()
        let index = Int(raw)
        return min(max(index, 0), items.count - 1)
    }

    private var isUserInteracting: Bool {
        scrollView.isTracking || scrollView.isDragging || scrollView.isDecelerating
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = bounds.size
        guard size.width > 0, size.height > 0 else { return }

        let inset = centeringInset
        if abs(scrollView.contentInset.top - inset) > 0.25 {
            scrollView.contentInset = UIEdgeInsets(top: inset, left: 0, bottom: inset, right: 0)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientMask.frame = scrollContainer.bounds
        CATransaction.commit()

        if size != lastLayoutSize {
            lastLayoutSize = size
            offsetRetryCount = 0
        }

        if let pending = pendingInitialIndex {
            pendingInitialIndex = nil
            selectedIndex = pending
        }

        // The stack's content size is only known after its own layout pass;
        // force it so the offset below is not clamped to the old size.
        scrollView.layoutIfNeeded()
        let expectedContentHeight = CGFloat(items.count) * rowHeight
        if scrollView.contentSize.height < expectedContentHeight {
            // Safety net for passes where UIKit has not propagated the
            // stack's height into the scroll view yet.
            scrollView.contentSize = CGSize(
                width: max(scrollView.bounds.width, scrollView.contentSize.width),
                height: expectedContentHeight
            )
        }

        // UIScrollView can clamp a programmatic offset back while its content
        // size is still settling, so keep re-applying the selected row until it
        // sticks (bounded, and never while the user is dragging).
        if !isUserInteracting {
            let target = targetOffset(for: selectedIndex)
            if abs(scrollView.contentOffset.y - target) > 0.5 {
                if offsetRetryCount < 3 {
                    offsetRetryCount += 1
                    scrollView.setContentOffset(CGPoint(x: 0, y: target), animated: false)
                    setNeedsLayout()
                }
            } else {
                offsetRetryCount = 0
            }
        }
        updateRowStyles()
    }

    private func updateRowStyles() {
        guard !rowViews.isEmpty else { return }
        let nearest = nearestIndex(forContentOffsetY: scrollView.contentOffset.y)
        // While the user scrolls the visible row wins; otherwise the
        // programmatic selection stays authoritative until its offset sticks.
        if isUserInteracting {
            selectedIndex = nearest
        }
        for (index, row) in rowViews.enumerated() {
            let distance = abs(CGFloat(index - nearest))
            let value: CGFloat = index == nearest ? 1.0 : max(0.25, 1.0 - distance * 0.3)
            row.apply(selected: index == nearest, rowAlpha: value)
        }
    }

    // MARK: Scrolling

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateRowStyles()
    }

    @objc private func rowTapped(_ sender: KeyboardWheelRowView) {
        guard sender.index != selectedIndex else { return }
        // The selection is reported by `settleSelection` when the scroll
        // animation finishes, exactly like a manual swipe.
        applyOffset(for: sender.index, animated: true)
    }

    func scrollViewWillEndDragging(
        _ scrollView: UIScrollView,
        withVelocity velocity: CGPoint,
        targetContentOffset: UnsafeMutablePointer<CGPoint>
    ) {
        guard !items.isEmpty else { return }
        let index = nearestIndex(forContentOffsetY: targetContentOffset.pointee.y)
        targetContentOffset.pointee = CGPoint(x: 0, y: targetOffset(for: index))
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate {
            settleSelection()
        }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        settleSelection()
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        settleSelection()
    }

    private func settleSelection() {
        guard !items.isEmpty else { return }
        let index = nearestIndex(forContentOffsetY: scrollView.contentOffset.y)
        let target = targetOffset(for: index)
        if abs(scrollView.contentOffset.y - target) > 0.25 {
            scrollView.setContentOffset(CGPoint(x: 0, y: target), animated: false)
        }
        selectedIndex = index
        updateRowStyles()
        if index != lastReportedIndex {
            lastReportedIndex = index
            onSelect?(index)
        }
    }
}
