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

        // The widest content row defines the shared key unit so every row on a
        // page uses the same key width. Without this, a 9-key row stretched to
        // the full width and looked misaligned next to a 10-key row.
        let contentRows = Array(layout.rows.dropLast())
        let reference = contentRows.max { lhs, rhs in
            let lhsWeight = totalWeight(of: lhs)
            let rhsWeight = totalWeight(of: rhs)
            if lhsWeight != rhsWeight { return lhsWeight < rhsWeight }
            return lhs.keys.count < rhs.keys.count
        }
        let referenceTotal = reference.map { totalWeight(of: $0) } ?? 1
        let referenceCount = reference?.keys.count ?? 1

        let contentRowCount = max(layout.rows.count - 1, 0)
        for (rowIndex, rowSpec) in layout.rows.enumerated() {
            let isBottomRow = rowIndex >= contentRowCount
            let isRTLContentRow = layout.contentIsRTL && !isBottomRow
            let row = makeRowView(
                rowSpec,
                isRTLContent: isRTLContentRow,
                language: layout.language,
                page: layout.page,
                shiftState: shiftState,
                referenceTotalWeight: isBottomRow ? totalWeight(of: rowSpec) : referenceTotal,
                referenceKeyCount: isBottomRow ? rowSpec.keys.count : referenceCount
            )
            rowsContainer.addArrangedSubview(row)
        }
    }

    private func totalWeight(of row: KeyboardRowSpec) -> Double {
        row.keys.reduce(0) { $0 + max($1.widthWeight, 0.0001) }
    }

    private func makeRowView(
        _ rowSpec: KeyboardRowSpec,
        isRTLContent: Bool,
        language: KeyboardLanguage,
        page: KeyboardPage,
        shiftState: ShiftState,
        referenceTotalWeight: Double,
        referenceKeyCount: Int
    ) -> UIView {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.backgroundColor = .clear
        // Key order is authored left-to-right. Arabic content rows are reversed
        // explicitly below, so the row must never be mirrored by a RTL system
        // locale (that would reverse QWERTY and double-reverse Arabic).
        row.semanticContentAttribute = .forceLeftToRight

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .fill
        stack.distribution = .fill
        stack.spacing = KeyboardMetrics.keySpacing
        stack.semanticContentAttribute = .forceLeftToRight
        stack.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: row.topAnchor),
            stack.bottomAnchor.constraint(equalTo: row.bottomAnchor),
            stack.centerXAnchor.constraint(equalTo: row.centerXAnchor)
        ])

        // Arabic content rows place the first key on the right. Reversing the
        // order keeps the shared unit-width math deterministic.
        let orderedSpecs = isRTLContent ? Array(rowSpec.keys.reversed()) : rowSpec.keys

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

            button.translatesAutoresizingMaskIntoConstraints = false
            stack.addArrangedSubview(button)

            let ratio = CGFloat(max(spec.widthWeight, 0.0001) / referenceTotalWeight)
            button.widthAnchor.constraint(
                equalTo: row.widthAnchor,
                multiplier: ratio,
                constant: -ratio * CGFloat(referenceKeyCount - 1) * KeyboardMetrics.keySpacing
            ).isActive = true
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
