import XCTest
@testable import MacCifrasCore

final class GlobalReaderSettingsTests: XCTestCase {
    func testSavedInstrumentAppliesWhenTheCifraHasIt() {
        XCTAssertEqual(
            GlobalReaderSettings.resolvedInstrument(
                saved: .ukulele,
                available: [.guitar, .ukulele, .keyboard]
            ),
            .ukulele
        )
    }

    func testSavedInstrumentFallsBackWithoutReplacingTheChoice() {
        XCTAssertEqual(
            GlobalReaderSettings.resolvedInstrument(
                saved: .ukulele,
                available: [.guitar, .keyboard]
            ),
            .guitar
        )
        XCTAssertEqual(
            GlobalReaderSettings.resolvedInstrument(saved: .cavaquinho, available: []),
            .cavaquinho
        )
    }
}
