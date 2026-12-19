import UIKit

// MARK: - Items and order

/// A language row shown in the keyboard's wheel picker. `symbolName` is used
/// for "auto-detect", which has no country flag.
struct KeyboardLanguagePickerItem: Equatable {
    static let autoID = "auto"

    let id: String
    let title: String
    let flagAssetName: String?
    let symbolName: String?

    static func items(for languageIDs: [String], includeAuto: Bool) -> [KeyboardLanguagePickerItem] {
        var result: [KeyboardLanguagePickerItem] = []
        if includeAuto {
            result.append(
                KeyboardLanguagePickerItem(
                    id: autoID,
                    title: "الكشف التلقائي",
                    flagAssetName: nil,
                    symbolName: "globe"
                )
            )
        }
        for id in KeyboardLanguagePickerOrder.ordered(languageIDs) {
            guard let language = TranslationLanguage.language(for: id) else { continue }
            result.append(
                KeyboardLanguagePickerItem(
                    id: id,
                    title: pickerTitle(for: language),
                    flagAssetName: language.flagAssetName,
                    symbolName: language.flagAssetName == nil ? "globe" : nil
                )
            )
        }
        return result
    }

    /// Short Arabic labels matching the compact picker design (the full
    /// accessibility names still say "Modern Standard Arabic").
    private static func pickerTitle(for language: TranslationLanguage) -> String {
        switch language.id {
        case "ar": return "العربية"
        case "zh-Hans": return "الصينية"
        default: return language.arabicName
        }
    }
}

/// Display order for the picker wheels. It mirrors the reference design:
/// English and Arabic sit near the middle with their neighbouring languages
/// visible above and below them instead of starting at the top edge.
enum KeyboardLanguagePickerOrder {
    static let preferred: [String] = [
        "de", "es", "en", "it", "pt", "tr", "ru", "zh-Hans", "ar", "fr", "ja", "ko", "hi"
    ]

    static func ordered(_ languageIDs: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for id in preferred where languageIDs.contains(id) && !seen.contains(id) {
            seen.insert(id)
            result.append(id)
        }
        for id in languageIDs where !seen.contains(id) {
            seen.insert(id)
            result.append(id)
        }
        return result
    }
}

// MARK: - Row

/// One row inside a wheel column. The row is a button so VoiceOver can
/// activate it, while its flag and label are laid out in a centered stack.
private final class KeyboardWheelRowButton: UIButton {
    let index: Int

    private let nameLabel = UILabel()
    private let iconContainer = UIView()
    private let iconView = UIImageView()
    private let stack = UIStackView()
    private var hasSelectedLook: Bool?

    init(
        index: Int,
        item: KeyboardLanguagePickerItem,
        iconPlacement: KeyboardWheelColumnView.IconPlacement
    ) {
        self.index = index
        super.init(frame: .zero)
        configure(item: item, iconPlacement: iconPlacement)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("KeyboardWheelRowButton is created in code")
    }

    private func configure(item: KeyboardLanguagePickerItem, iconPlacement: KeyboardWheelColumnView.IconPlacement) {
        semanticContentAttribute = .forceLeftToRight
        backgroundColor = .clear
        accessibilityLabel = item.title
        accessibilityHint = "اختر اللغة"
        accessibilityTraits = .button

        iconContainer.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.isUserInteractionEnabled = false
        iconContainer.clipsToBounds = true
        iconContainer.layer.cornerRadius = 10
        iconContainer.backgroundColor = KeyboardTheme.pickerControlBackground

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.isUserInteractionEnabled = false
        if let flagAssetName = item.flagAssetName, let flag = UIImage(named: flagAssetName) {
            iconView.image = flag
            iconView.contentMode = .scaleAspectFill
        } else if let symbolName = item.symbolName {
            iconView.image = UIImage(
                systemName: symbolName,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
            )
            iconView.contentMode = .center
            iconView.tintColor = KeyboardTheme.keyText
        }
        iconContainer.addSubview(iconView)
        NSLayoutConstraint.activate([
            iconContainer.widthAnchor.constraint(equalToConstant: 20),
            iconContainer.heightAnchor.constraint(equalToConstant: 20),
            iconView.leadingAnchor.constraint(equalTo: iconContainer.leadingAnchor),
            iconView.trailingAnchor.constraint(equalTo: iconContainer.trailingAnchor),
            iconView.topAnchor.constraint(equalTo: iconContainer.topAnchor),
            iconView.bottomAnchor.constraint(equalTo: iconContainer.bottomAnchor)
        ])

        nameLabel.text = item.title
        nameLabel.font = UIFont.systemFont(ofSize: 17, weight: .regular)
        nameLabel.textColor = KeyboardTheme.keyText
        nameLabel.textAlignment = .center
        nameLabel.numberOfLines = 1
        nameLabel.adjustsFontSizeToFitWidth = true
        nameLabel.minimumScaleFactor = 0.72
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 5
        stack.semanticContentAttribute = .forceLeftToRight
        stack.isUserInteractionEnabled = false
        switch iconPlacement {
        case .leading:
            stack.addArrangedSubview(iconContainer)
            stack.addArrangedSubview(nameLabel)
        case .trailing:
            stack.addArrangedSubview(nameLabel)
            stack.addArrangedSubview(iconContainer)
        }
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -6)
        ])
    }

    func apply(selected: Bool, rowAlpha: CGFloat) {
        if hasSelectedLook != selected {
            hasSelectedLook = selected
            nameLabel.font = UIFont.systemFont(ofSize: 17, weight: selected ? .bold : .regular)
            accessibilityTraits = selected ? [.button, .selected] : [.button]
        }
        let clampedAlpha = min(max(rowAlpha, 0), 1)
        if abs(stack.alpha - clampedAlpha) > 0.005 {
            stack.alpha = clampedAlpha
        }
    }
}

// MARK: - Wheel column

/// One vertical wheel: a fixed center highlight pill with a masking gradient
/// over a snapping scroll view of flag + language rows.
final class KeyboardWheelColumnView: UIView, UIScrollViewDelegate {
    enum IconPlacement {
        case leading
        case trailing
    }

    var onSelect: ((Int) -> Void)?

    private(set) var items: [KeyboardLanguagePickerItem] = []
    private(set) var selectedIndex = 0

    /// Holds the scroll view and owns the fixed gradient mask, so the fade
    /// stays pinned to the wheel's edges while the rows scroll underneath.
    private let scrollContainer = UIView()
    private let scrollView = UIScrollView()
    private let highlightPill = UIView()
    private let gradientMask = CAGradientLayer()
    private let iconPlacement: IconPlacement
    private let rowHeight: CGFloat = 28

    private var rowButtons: [KeyboardWheelRowButton] = []
    private var lastLayoutSize: CGSize = .zero
    private var pendingInitialIndex: Int?
    private var lastReportedIndex = 0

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

        scrollContainer.backgroundColor = .clear
        scrollContainer.clipsToBounds = true
        scrollContainer.semanticContentAttribute = .forceLeftToRight
        addSubview(scrollContainer)

        scrollView.backgroundColor = .clear
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.decelerationRate = .fast
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.semanticContentAttribute = .forceLeftToRight
        scrollView.delegate = self
        scrollContainer.addSubview(scrollView)

        gradientMask.colors = [
            UIColor.clear.cgColor,
            UIColor.black.cgColor,
            UIColor.black.cgColor,
            UIColor.clear.cgColor
        ]
        gradientMask.locations = [0.0, 0.26, 0.74, 1.0]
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

        for button in rowButtons {
            button.removeFromSuperview()
        }
        rowButtons = items.enumerated().map { index, item in
            let button = KeyboardWheelRowButton(
                index: index,
                item: item,
                iconPlacement: iconPlacement
            )
            button.addTarget(self, action: #selector(rowTapped(_:)), for: .touchUpInside)
            scrollView.addSubview(button)
            return button
        }
        setNeedsLayout()
        if bounds.width > 0, bounds.height > 0 {
            layoutIfNeeded()
        }
    }

    /// Programmatic selection (swap or collision adjustment). It deliberately
    /// does not fire `onSelect`, so the owner's pending state stays in charge.
    func selectRow(_ index: Int, animated: Bool) {
        guard !items.isEmpty else { return }
        let clamped = min(max(index, 0), items.count - 1)
        selectedIndex = clamped
        lastReportedIndex = clamped
        let target = CGPoint(x: 0, y: offset(for: clamped))
        if animated {
            scrollView.setContentOffset(target, animated: true)
        } else {
            scrollView.setContentOffset(target, animated: false)
            updateRowStyles()
        }
    }

    // MARK: Layout

    private var centeringInset: CGFloat {
        max((bounds.height - rowHeight) / 2, 0)
    }

    private func offset(for index: Int) -> CGFloat {
        CGFloat(index) * rowHeight - centeringInset
    }

    private func nearestIndex(forContentOffsetY y: CGFloat) -> Int {
        guard !items.isEmpty else { return 0 }
        let raw = ((y + centeringInset) / rowHeight).rounded()
        let index = Int(raw)
        return min(max(index, 0), items.count - 1)
    }

    private var centeredIndex: Int {
        nearestIndex(forContentOffsetY: scrollView.contentOffset.y)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = bounds.size
        guard size.width > 0, size.height > 0 else { return }

        let inset = centeringInset
        let sizeChanged = lastLayoutSize != size
        highlightPill.frame = CGRect(
            x: 0,
            y: (size.height - rowHeight) / 2,
            width: size.width,
            height: rowHeight
        )
        scrollContainer.frame = bounds
        scrollView.frame = scrollContainer.bounds

        if sizeChanged {
            lastLayoutSize = size
            scrollView.contentInset = UIEdgeInsets(top: inset, left: 0, bottom: inset, right: 0)
            scrollView.contentSize = CGSize(
                width: size.width,
                height: CGFloat(items.count) * rowHeight
            )
            for (index, button) in rowButtons.enumerated() {
                button.frame = CGRect(
                    x: 0,
                    y: CGFloat(index) * rowHeight,
                    width: size.width,
                    height: rowHeight
                )
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            gradientMask.frame = scrollContainer.bounds
            CATransaction.commit()
        }

        if let initialIndex = pendingInitialIndex {
            pendingInitialIndex = nil
            let clamped = items.isEmpty ? 0 : min(max(initialIndex, 0), items.count - 1)
            selectedIndex = clamped
            lastReportedIndex = clamped
            scrollView.setContentOffset(CGPoint(x: 0, y: offset(for: clamped)), animated: false)
        } else if sizeChanged, !items.isEmpty {
            scrollView.setContentOffset(CGPoint(x: 0, y: offset(for: selectedIndex)), animated: false)
        }
        updateRowStyles()
    }

    private func updateRowStyles() {
        guard !rowButtons.isEmpty else { return }
        let nearest = centeredIndex
        if selectedIndex != nearest {
            selectedIndex = nearest
        }
        let centerContentY = scrollView.contentOffset.y + scrollView.bounds.height / 2
        for (index, button) in rowButtons.enumerated() {
            let distance = abs(button.frame.midY - centerContentY) / rowHeight
            let alpha: CGFloat = index == nearest ? 1.0 : max(0.18, 1.0 - distance * 0.28)
            button.apply(selected: index == nearest, rowAlpha: alpha)
        }
    }

    // MARK: Scrolling

    @objc private func rowTapped(_ sender: UIButton) {
        guard let sender = sender as? KeyboardWheelRowButton else { return }
        guard sender.index != centeredIndex || abs(scrollView.contentOffset.y - offset(for: sender.index)) > 0.5 else {
            return
        }
        scrollView.setContentOffset(CGPoint(x: 0, y: offset(for: sender.index)), animated: true)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateRowStyles()
    }

    func scrollViewWillEndDragging(
        _ scrollView: UIScrollView,
        withVelocity velocity: CGPoint,
        targetContentOffset: UnsafeMutablePointer<CGPoint>
    ) {
        guard !items.isEmpty else { return }
        let index = nearestIndex(forContentOffsetY: targetContentOffset.pointee.y)
        targetContentOffset.pointee = CGPoint(x: 0, y: offset(for: index))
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
        let index = centeredIndex
        let targetY = offset(for: index)
        if abs(scrollView.contentOffset.y - targetY) > 0.25 {
            scrollView.setContentOffset(CGPoint(x: 0, y: targetY), animated: false)
        }
        selectedIndex = index
        updateRowStyles()
        if index != lastReportedIndex {
            lastReportedIndex = index
            onSelect?(index)
        }
    }
}

// MARK: - Picker overlay

/// Full-keyboard language picker styled after the reference design: a centered
/// title with a circular checkmark on the top-left, a target wheel on the left,
/// a source wheel on the right, and a circular swap button between them.
final class KeyboardLanguagePickerView: UIView {
    var onConfirm: ((String, String) -> Void)?
    var onInteraction: (() -> Void)?

    private let titleLabel = UILabel()
    private let confirmButton = UIButton(type: .system)
    private let swapButton = UIButton(type: .system)
    private let targetColumn = KeyboardWheelColumnView(iconPlacement: .trailing)
    private let sourceColumn = KeyboardWheelColumnView(iconPlacement: .leading)
    private let wheelAreaGuide = UILayoutGuide()

    private var sourceItems: [KeyboardLanguagePickerItem] = []
    private var targetItems: [KeyboardLanguagePickerItem] = []
    private var pendingSourceID = "en"
    private var pendingTargetID = "ar"

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("KeyboardLanguagePickerView is created in code")
    }

    // MARK: Setup

    private func setup() {
        backgroundColor = KeyboardTheme.pickerBackground
        semanticContentAttribute = .forceLeftToRight
        clipsToBounds = true
        accessibilityViewIsModal = true

        titleLabel.text = "تغيير اللغة"
        titleLabel.font = UIFont.systemFont(ofSize: 17, weight: .bold)
        titleLabel.textColor = KeyboardTheme.keyText
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        var confirmConfiguration = UIButton.Configuration.plain()
        confirmConfiguration.image = UIImage(
            systemName: "checkmark",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)
        )
        confirmConfiguration.baseForegroundColor = KeyboardTheme.keyText
        confirmConfiguration.contentInsets = .zero
        confirmConfiguration.background.backgroundColor = KeyboardTheme.pickerControlBackground
        confirmConfiguration.background.cornerRadius = 17
        confirmButton.configuration = confirmConfiguration
        confirmButton.translatesAutoresizingMaskIntoConstraints = false
        confirmButton.accessibilityLabel = "تطبيق اللغة"
        confirmButton.accessibilityHint = "يحفظ اللغتين المختارتين ويعود إلى لوحة المفاتيح"
        confirmButton.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)
        addSubview(confirmButton)

        var swapConfiguration = UIButton.Configuration.plain()
        swapConfiguration.image = UIImage(
            systemName: "arrow.left.arrow.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .bold)
        )
        swapConfiguration.baseForegroundColor = KeyboardTheme.keyText
        swapConfiguration.contentInsets = .zero
        swapConfiguration.background.backgroundColor = KeyboardTheme.pickerControlBackground
        swapConfiguration.background.cornerRadius = 17
        swapButton.configuration = swapConfiguration
        swapButton.translatesAutoresizingMaskIntoConstraints = false
        swapButton.accessibilityLabel = "تبديل اللغتين"
        swapButton.addTarget(self, action: #selector(swapTapped), for: .touchUpInside)
        addSubview(swapButton)

        targetColumn.translatesAutoresizingMaskIntoConstraints = false
        sourceColumn.translatesAutoresizingMaskIntoConstraints = false
        targetColumn.onSelect = { [weak self] index in
            self?.sourceOrTargetSelected(index, isSource: false)
        }
        sourceColumn.onSelect = { [weak self] index in
            self?.sourceOrTargetSelected(index, isSource: true)
        }
        addLayoutGuide(wheelAreaGuide)
        addSubview(targetColumn)
        addSubview(sourceColumn)

        NSLayoutConstraint.activate([
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: topAnchor, constant: 24),

            confirmButton.leftAnchor.constraint(equalTo: leftAnchor, constant: 8),
            confirmButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            confirmButton.widthAnchor.constraint(equalToConstant: 34),
            confirmButton.heightAnchor.constraint(equalToConstant: 34),

            wheelAreaGuide.topAnchor.constraint(equalTo: topAnchor, constant: 46),
            wheelAreaGuide.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -2),
            wheelAreaGuide.leadingAnchor.constraint(equalTo: leadingAnchor),
            wheelAreaGuide.trailingAnchor.constraint(equalTo: trailingAnchor),

            swapButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            swapButton.centerYAnchor.constraint(equalTo: wheelAreaGuide.centerYAnchor),
            swapButton.widthAnchor.constraint(equalToConstant: 34),
            swapButton.heightAnchor.constraint(equalToConstant: 34),

            // The target wheel is on the physical left and the source wheel on
            // the physical right, matching the reference layout and the toolbar
            // pills (source on the right, target on the left).
            targetColumn.leftAnchor.constraint(equalTo: leftAnchor, constant: 4),
            targetColumn.rightAnchor.constraint(equalTo: swapButton.leftAnchor, constant: -6),
            targetColumn.topAnchor.constraint(equalTo: wheelAreaGuide.topAnchor),
            targetColumn.bottomAnchor.constraint(equalTo: wheelAreaGuide.bottomAnchor),

            sourceColumn.leftAnchor.constraint(equalTo: swapButton.rightAnchor, constant: 6),
            sourceColumn.rightAnchor.constraint(equalTo: rightAnchor, constant: -4),
            sourceColumn.topAnchor.constraint(equalTo: wheelAreaGuide.topAnchor),
            sourceColumn.bottomAnchor.constraint(equalTo: wheelAreaGuide.bottomAnchor)
        ])
    }

    // MARK: Configuration

    func configure(sourceID: String, targetID: String, availableLanguageIDs: [String]) {
        let validIDs = availableLanguageIDs.filter { TranslationLanguage.language(for: $0) != nil }
        let ids = validIDs.isEmpty ? TranslationLanguage.phrasebookLanguageIDs : validIDs

        sourceItems = KeyboardLanguagePickerItem.items(for: ids, includeAuto: true)
        targetItems = KeyboardLanguagePickerItem.items(for: ids, includeAuto: false)

        var source = sourceID
        if source != KeyboardLanguagePickerItem.autoID, !ids.contains(source) {
            source = ids.contains("en") ? "en" : (ids.first ?? "en")
        }
        var target = ids.contains(targetID) ? targetID : (ids.contains("ar") ? "ar" : (ids.first ?? "ar"))
        if source != KeyboardLanguagePickerItem.autoID, source == target {
            target = replacementTargetID(excluding: source, preferred: source)
        }

        pendingSourceID = source
        pendingTargetID = target

        let sourceIndex = sourceItems.firstIndex { $0.id == source } ?? 0
        let targetIndex = targetItems.firstIndex { $0.id == target } ?? 0
        sourceColumn.setItems(sourceItems, selectedIndex: sourceIndex)
        targetColumn.setItems(targetItems, selectedIndex: targetIndex)
        updateSwapAppearance()
    }

    private func updateSwapAppearance() {
        let enabled = pendingSourceID != KeyboardLanguagePickerItem.autoID
        swapButton.isEnabled = enabled
        swapButton.alpha = enabled ? 1.0 : 0.4
        swapButton.accessibilityHint = enabled ? nil : "غير متاح مع الكشف التلقائي"
    }

    // MARK: Selection

    private func sourceOrTargetSelected(_ index: Int, isSource: Bool) {
        if isSource {
            sourceColumnSelected(index)
        } else {
            targetColumnSelected(index)
        }
    }

    private func sourceColumnSelected(_ index: Int) {
        guard sourceItems.indices.contains(index) else { return }
        let newID = sourceItems[index].id
        guard newID != pendingSourceID else { return }
        let oldSource = pendingSourceID
        pendingSourceID = newID
        updateSwapAppearance()

        if newID != KeyboardLanguagePickerItem.autoID, newID == pendingTargetID {
            let replacement = replacementTargetID(excluding: newID, preferred: oldSource)
            pendingTargetID = replacement
            if let replacementIndex = targetItems.firstIndex(where: { $0.id == replacement }) {
                targetColumn.selectRow(replacementIndex, animated: true)
            }
        }
        onInteraction?()
    }

    private func targetColumnSelected(_ index: Int) {
        guard targetItems.indices.contains(index) else { return }
        let newID = targetItems[index].id
        guard newID != pendingTargetID else { return }
        let oldTarget = pendingTargetID
        pendingTargetID = newID

        if pendingSourceID != KeyboardLanguagePickerItem.autoID, newID == pendingSourceID {
            let replacement = oldTarget
            pendingSourceID = replacement
            if let replacementIndex = sourceItems.firstIndex(where: { $0.id == replacement }) {
                sourceColumn.selectRow(replacementIndex, animated: true)
            }
            updateSwapAppearance()
        }
        onInteraction?()
    }

    private func replacementTargetID(excluding excludedID: String, preferred: String) -> String {
        if preferred != KeyboardLanguagePickerItem.autoID,
           preferred != excludedID,
           targetItems.contains(where: { $0.id == preferred }) {
            return preferred
        }
        for candidate in ["ar", "en"] where candidate != excludedID {
            if targetItems.contains(where: { $0.id == candidate }) {
                return candidate
            }
        }
        return targetItems.first(where: { $0.id != excludedID })?.id ?? excludedID
    }

    // MARK: Actions

    @objc private func swapTapped() {
        guard pendingSourceID != KeyboardLanguagePickerItem.autoID else { return }
        let oldSource = pendingSourceID
        let oldTarget = pendingTargetID
        pendingSourceID = oldTarget
        pendingTargetID = oldSource
        if let sourceIndex = sourceItems.firstIndex(where: { $0.id == pendingSourceID }) {
            sourceColumn.selectRow(sourceIndex, animated: true)
        }
        if let targetIndex = targetItems.firstIndex(where: { $0.id == pendingTargetID }) {
            targetColumn.selectRow(targetIndex, animated: true)
        }
        updateSwapAppearance()
        onInteraction?()
    }

    @objc private func confirmTapped() {
        onConfirm?(pendingSourceID, pendingTargetID)
    }
}
