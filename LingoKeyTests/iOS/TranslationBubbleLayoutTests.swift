import XCTest
import UIKit

final class TranslationBubbleLayoutTests: XCTestCase {
    private func bubble(text: String) -> TranslationBubbleView {
        let bubble = TranslationBubbleView()
        bubble.configure(text: text)
        return bubble
    }

    private let longText = String(repeating: "هذه جملة طويلة لاختبار حجم الفقاعة. ", count: 6)

    func testShortTextKeepsMinimumWidth() {
        let short = bubble(text: "مرحبًا")
        XCTAssertEqual(short.preferredWidth(maxWidth: 400), 120, accuracy: 0.5)
    }

    func testLongTextUsesFullAvailableWidth() {
        let long = bubble(text: longText)
        XCTAssertEqual(long.preferredWidth(maxWidth: 400), 400, accuracy: 0.5)
    }

    func testWidthIsNotStuckAfterHeightMeasurement() {
        let long = bubble(text: longText)
        _ = long.preferredHeight(forWidth: 120)
        XCTAssertEqual(long.preferredWidth(maxWidth: 400), 400, accuracy: 0.5)
    }

    func testHeightGrowsWithTextLength() {
        let short = bubble(text: "مرحبًا")
        let long = bubble(text: longText)
        XCTAssertGreaterThan(long.preferredHeight(forWidth: 200), short.preferredHeight(forWidth: 200))
    }
}
