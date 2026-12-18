import UIKit

/// Root view of the keyboard extension: compact toolbar, optional clipboard
/// suggestion banner, optional translation panel, and four key rows rendered
/// from pure layout data. Ordinary key insertion never touches this view's
/// hierarchy; rows are only rebuilt when the layout, page, or shift state
/// actually changes.
final class KeyboardView: UIView {
    let toolbarView = KeyboardToolbarView()
    let bannerView = ClipboardSuggestionBannerView()
    let panelView = KeyboardResultPanelView()

    var onKeyTap: ((KeySpec, KeyboardKeyButton) -> Void)?
    var onBackspacePress: ((Bool) -> Void)?
    var contentHeightDidChange: (() -> Void)?

    private let rowsContainer = UIStackView()
    private var bannerHeightConstraint: NSLayoutConstraint?
    private var panelHeightConstraint: NSLayoutConstraint?
    private(set) var showsBanner = false
    private(set) var showsPanel = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("KeyboardView is created in code")
    }

    private func setup() {
        backgroundColor = KeyboardTheme.background

        toolbarView.translatesAutoresizingMaskIntoConstraints = false
        bannerView.translatesAutoresizingMaskIntoConstraints = false
        panelView.translatesAutoresizingMaskIntoConstraints = false
        rowsContainer.translatesAutoresizingMaskIntoConstraints = false

        bannerView.isHidden = true
        panelView.isHidden = true

        rowsContainer.axis = .vertical
        rowsContainer.alignment = .fill
        rowsContainer.distribution = .fillEqually
        rowsContainer.spacing = KeyboardMetrics.rowSpacing

        addSubview(toolbarView)
        addSubview(bannerView)
        addSubview(panelView)
        addSubview(rowsContainer)

        let bannerHeight = bannerView.heightAnchor.constraint(equalToConstant: 0)
        let panelHeight = panelView.heightAnchor.constraint(equalToConstant: 0)
        bannerHeightConstraint = bannerHeight
        panelHeightConstraint = panelHeight

        NSLayoutConstraint.activate([
            toolbarView.topAnchor.constraint(equalTo: topAnchor),
            toolbarView.leadingAnchor.constraint(equalTo: leadingAnchor),
            toolbarView.trailingAnchor.constraint(equalTo: trailingAnchor),
            toolbarView.heightAnchor.constraint(equalToConstant: KeyboardMetrics.toolbarHeight),

            bannerView.topAnchor.constraint(equalTo: toolbarView.bottomAnchor),
            bannerView.leadingAnchor.constraint(equalTo: leadingAnchor),
            bannerView.trailingAnchor.constraint(equalTo: trailingAnchor),
            bannerHeight,

            panelView.topAnchor.constraint(equalTo: bannerView.bottomAnchor),
            panelView.leadingAnchor.constraint(equalTo: leadingAnchor),
            panelView.trailingAnchor.constraint(equalTo: trailingAnchor),
            panelHeight,

            rowsContainer.topAnchor.constraint(equalTo: panelView.bottomAnchor, constant: KeyboardMetrics.keysVerticalPadding),
            rowsContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: KeyboardMetrics.horizontalInset),
            rowsContainer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -KeyboardMetrics.horizontalInset),
            rowsContainer.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -KeyboardMetrics.keysVerticalPadding)
        ])
    }

    // MARK: Optional regions

    func setBannerVisible(_ visible: Bool) {
        guard visible != showsBanner else { return }
        showsBanner = visible
        bannerView.isHidden = !visible
        bannerHeightConstraint?.constant = visible ? KeyboardMetrics.bannerHeight : 0
        contentHeightDidChange?()
    }

    func setPanelState(_ state: KeyboardPanelState) {
        panelView.configure(state: state)
        let visible = state != .hidden
        guard visible != showsPanel else { return }
        showsPanel = visible
        panelView.isHidden = !visible
        panelHeightConstraint?.constant = visible ? KeyboardMetrics.panelHeight : 0
        contentHeightDidChange?()
    }

    // MARK: Keys

    func render(layout: KeyboardLayoutSpec, shiftState: ShiftState) {
        for view in rowsContainer.arrangedSubviews {
            rowsContainer.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let contentRowCount = max(layout.rows.count - 1, 0)
        for (rowIndex, rowSpec) in layout.rows.enumerated() {
            let isRTLContentRow = layout.contentIsRTL && rowIndex < contentRowCount
            let row = makeRowView(
                rowSpec,
                isRTLContent: isRTLContentRow,
                language: layout.language,
                page: layout.page,
                shiftState: shiftState
            )
            rowsContainer.addArrangedSubview(row)
        }
    }

    private func makeRowView(
        _ rowSpec: KeyboardRowSpec,
        isRTLContent: Bool,
        language: KeyboardLanguage,
        page: KeyboardPage,
        shiftState: ShiftState
    ) -> UIView {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.backgroundColor = .clear

        // Arabic content rows place the first key on the right. Reversing the
        // view order keeps Auto Layout constraints simple and deterministic.
        let orderedSpecs = isRTLContent ? Array(rowSpec.keys.reversed()) : rowSpec.keys
        var placed: [(button: KeyboardKeyButton, spec: KeySpec)] = []

        for spec in orderedSpecs {
            var symbolOverride: String?
            var isActive = false
            if spec.kind == .shift {
                if language == .english {
                    symbolOverride = shiftState == .locked ? "capslock.fill" : "shift.fill"
                    isActive = shiftState != .off
                } else {
                    symbolOverride = "shift.fill"
                    isActive = page == .arabicDiacritics
                }
            }

            let button = KeyboardKeyButton(spec: spec, symbolOverride: symbolOverride, isActive: isActive)
            switch spec.kind {
            case .backspace:
                button.addTarget(self, action: #selector(backspaceDown), for: .touchDown)
                button.addTarget(
                    self,
                    action: #selector(backspaceUp),
                    for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit]
                )
            default:
                button.addTarget(self, action: #selector(keyTapped(_:)), for: .touchUpInside)
            }

            if spec.kind == .shift {
                if language == .arabic {
                    button.accessibilityLabel = page == .arabicDiacritics
                        ? "العودة إلى الحروف العربية"
                        : "الحركات والهمزات العربية"
                } else {
                    switch shiftState {
                    case .locked: button.accessibilityLabel = "قفل الأحرف الكبيرة مفعّل"
                    case .oneShot: button.accessibilityLabel = "Shift مفعّل"
                    case .off: button.accessibilityLabel = "Shift"
                    }
                }
            } else if spec.kind == .layoutSwitch {
                button.accessibilityLabel = language == .english
                    ? "التبديل إلى لوحة المفاتيح العربية"
                    : "التبديل إلى لوحة المفاتيح الإنجليزية"
            }

            placed.append((button, spec))
        }

        guard let first = placed.first else { return row }
        let firstWeight = max(first.spec.widthWeight, 0.0001)

        for (index, item) in placed.enumerated() {
            let button = item.button
            row.addSubview(button)
            NSLayoutConstraint.activate([
                button.topAnchor.constraint(equalTo: row.topAnchor),
                button.bottomAnchor.constraint(equalTo: row.bottomAnchor)
            ])
            if index == 0 {
                button.leadingAnchor.constraint(equalTo: row.leadingAnchor).isActive = true
            } else {
                let previous = placed[index - 1].button
                button.leadingAnchor.constraint(
                    equalTo: previous.trailingAnchor,
                    constant: KeyboardMetrics.keySpacing
                ).isActive = true
            }
            if index == placed.count - 1 {
                button.trailingAnchor.constraint(equalTo: row.trailingAnchor).isActive = true
            }
            let ratio = CGFloat(item.spec.widthWeight / firstWeight)
            if abs(ratio - 1) > 0.001 {
                button.widthAnchor.constraint(equalTo: first.button.widthAnchor, multiplier: ratio).isActive = true
            }
        }
        return row
    }

    // MARK: Events

    @objc private func keyTapped(_ sender: KeyboardKeyButton) {
        onKeyTap?(sender.spec, sender)
    }

    @objc private func backspaceDown() {
        onBackspacePress?(true)
    }

    @objc private func backspaceUp() {
        onBackspacePress?(false)
    }
}
