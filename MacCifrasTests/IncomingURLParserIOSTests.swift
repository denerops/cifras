import XCTest
@testable import MacCifrasCore

/// iOS share/deep-link entry points rely on Cifra Club URL normalization.
final class IncomingURLParserIOSTests: XCTestCase {
    func testNormalizeURLAcceptsCifraClubHosts() throws {
        let url = try CifraClubClient.normalizeURL(
            from: "https://www.cifraclub.com.br/legiao-urbana/tempo-perdido"
        )
        XCTAssertEqual(url.host, "www.cifraclub.com.br")
        XCTAssertTrue(url.absoluteString.hasSuffix("/"))
    }

    func testNormalizeURLRejectsOtherHosts() {
        XCTAssertThrowsError(
            try CifraClubClient.normalizeURL(from: "https://open.spotify.com/track/1")
        )
    }
}
