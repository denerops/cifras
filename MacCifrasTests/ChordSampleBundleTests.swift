import XCTest
@testable import MacCifrasCore

final class ChordSampleBundleTests: XCTestCase {
    func testBundledInstrumentNotesExist() {
        XCTAssertNotNil(ChordSampleBundle.data(bank: 1, midi: 40), "guitar E2")
        XCTAssertNotNil(ChordSampleBundle.data(bank: 0, midi: 60), "keyboard C4")
        XCTAssertNotNil(ChordSampleBundle.data(bank: 3, midi: 60), "ukulele C4")
    }
}
