import XCTest
import UIKit

/// Verifies the wheel rows used by the keyboard language picker actually lay
/// out the flag badge and the language name inside the row, and that the
/// selected row lines up with the fixed highlight pill.
final class KeyboardWheelLayoutTests: XCTestCase {
    private let items = [
        KeyboardLanguagePickerItem(id: "en", title: "الإنجليزية", flagAssetName: nil, symbolName: "globe"),
        KeyboardLanguagePickerItem(id: "ar", title: "العربية", flagAssetName: nil, symbolName: "globe"),
        KeyboardLanguagePickerItem(id: "fr", title: "الفرنسية", flagAssetName: nil, symbolName: "globe")
    ]

    // MARK: Row layout

    func testLeadingRowShowsFlagBeforeVisibleName() {
        let row = KeyboardWheelRowView(index: 0, item: items[0], iconPlacement: .leading)
        row.frame = CGRect(x: 0, y: 0, width: 181, height: 34)
        row.layoutIfNeeded()

        guard let label = label(in: row), let icon = iconContainer(in: row) else {
            return XCTFail("Row is missing its name label or flag badge")
        }
        let labelFrame = label.convert(label.bounds, to: row)
        let iconFrame = icon.convert(icon.bounds, to: row)

        XCTAssertEqual(label.text, "الإنجليزية")
        XCTAssertGreaterThan(labelFrame.width, 20, "Language name collapsed to nothing")
        XCTAssertGreaterThan(labelFrame.height, 10)
        XCTAssertTrue(row.bounds.contains(labelFrame), "Language name falls outside the row")
        XCTAssertLessThan(iconFrame.maxX, labelFrame.minX, "Flag must precede the name")
        XCTAssertEqual(iconFrame.midY, labelFrame.midY, accuracy: 0.5)
    }

    func testTrailingRowShowsNameBeforeFlag() {
        let row = KeyboardWheelRowView(index: 0, item: items[1], iconPlacement: .trailing)
        row.frame = CGRect(x: 0, y: 0, width: 181, height: 34)
        row.layoutIfNeeded()

        guard let label = label(in: row), let icon = iconContainer(in: row) else {
            return XCTFail("Row is missing its name label or flag badge")
        }
        let labelFrame = label.convert(label.bounds, to: row)
        let iconFrame = icon.convert(icon.bounds, to: row)

        XCTAssertEqual(label.text, "العربية")
        XCTAssertGreaterThan(labelFrame.width, 20, "Language name collapsed to nothing")
        XCTAssertTrue(row.bounds.contains(labelFrame), "Language name falls outside the row")
        XCTAssertGreaterThan(iconFrame.minX, labelFrame.maxX, "Flag must follow the name")
        XCTAssertEqual(iconFrame.midY, labelFrame.midY, accuracy: 0.5)
    }

    func testLongNameStaysInsideTheRow() {
        let longItem = KeyboardLanguagePickerItem(
            id: "zh-Hans",
            title: "الصينية المبسطة",
            flagAssetName: nil,
            symbolName: "globe"
        )
        let row = KeyboardWheelRowView(index: 0, item: longItem, iconPlacement: .leading)
        row.frame = CGRect(x: 0, y: 0, width: 150, height: 34)
        row.layoutIfNeeded()

        guard let label = label(in: row) else {
            return XCTFail("Row is missing its name label")
        }
        let labelFrame = label.convert(label.bounds, to: row)
        XCTAssertGreaterThan(labelFrame.width, 20)
        XCTAssertTrue(row.bounds.contains(labelFrame), "Long language name falls outside the row")
    }

    // MARK: Wheel alignment

    func testSelectedWheelRowAlignsWithHighlightPill() {
        // A window matches the real keyboard and lets UIKit settle the scroll
        // view's content size before the offset is asserted.
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 300))
        window.isHidden = false
        defer { window.isHidden = true }

        for selected in [0, 1, 2] {
            let column = KeyboardWheelColumnView(iconPlacement: .leading)
            window.addSubview(column)
            column.frame = CGRect(x: 0, y: 0, width: 181, height: 200)
            column.setItems(items, selectedIndex: selected)
            window.layoutIfNeeded()
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
            column.layoutIfNeeded()

            let rows = rows(in: column).sorted { $0.index < $1.index }
            XCTAssertEqual(rows.count, items.count)
            guard rows.indices.contains(selected) else { continue }
            let frame = rows[selected].convert(rows[selected].bounds, to: column)
            if abs(frame.midY - column.bounds.midY) > 1.0 {
                print("WHEEL DEBUG selected=\(selected)\n\(dump(column))")
            }
            XCTAssertEqual(frame.midY, column.bounds.midY, accuracy: 1.0, "row \(selected) is not centered on the pill")
            column.removeFromSuperview()
        }
    }

    // MARK: Helpers

    private func rows(in view: UIView) -> [KeyboardWheelRowView] {
        view.allSubviews.compactMap { $0 as? KeyboardWheelRowView }
    }

    private func label(in row: UIView) -> UILabel? {
        row.allSubviews.compactMap { $0 as? UILabel }.first
    }

    private func iconContainer(in row: UIView) -> UIView? {
        row.allSubviews.compactMap { $0 as? UIImageView }.first?.superview
    }

    private func dump(_ view: UIView, indent: String = "") -> String {
        var text = "\(indent)\(type(of: view)) frame=\(view.frame) bounds=\(view.bounds)\n"
        for subview in view.subviews {
            text += dump(subview, indent: indent + "  ")
        }
        return text
    }
}

private extension UIView {
    var allSubviews: [UIView] {
        subviews + subviews.flatMap { $0.allSubviews }
    }
}
