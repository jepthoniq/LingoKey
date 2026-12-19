import UIKit

// MARK: - Items and order

extension KeyboardLanguagePickerItem {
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

            wheelAreaGuide.topAnchor.constraint(equalTo: topAnchor, constant: 48),
            wheelAreaGuide.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -4),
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
