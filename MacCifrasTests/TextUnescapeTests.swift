import XCTest
@testable import MacCifrasCore

final class TextUnescapeTests: XCTestCase {
    func testHexNumericEntityBecomesApostrophe() {
        XCTAssertEqual(
            TextUnescape.htmlEntities("Why&#x27;re you scared? (I&#x27;m not scared)"),
            "Why're you scared? (I'm not scared)"
        )
        XCTAssertEqual(TextUnescape.htmlEntities("Don&#X27;t"), "Don't")
    }

    func testDecimalAndNamedEntities() {
        XCTAssertEqual(TextUnescape.htmlEntities("It&#39;s"), "It's")
        XCTAssertEqual(TextUnescape.htmlEntities("rock &amp; roll"), "rock & roll")
        XCTAssertEqual(TextUnescape.htmlEntities("say &quot;hi&quot;"), "say \"hi\"")
        XCTAssertEqual(TextUnescape.htmlEntities("&apos;"), "'")
    }

    func testLeavesBareAmpersandAndUnknownEntities() {
        XCTAssertEqual(TextUnescape.htmlEntities("rock & roll"), "rock & roll")
        XCTAssertEqual(TextUnescape.htmlEntities("&unknown;"), "&unknown;")
    }

    func testDisplayStringDecodesJSThenHTML() {
        XCTAssertEqual(
            TextUnescape.displayString("Don\\u0027t look &#x27;em in the eye"),
            "Don't look 'em in the eye"
        )
    }
}
