import XCTest
@testable import MacCifrasCore

final class CifraClubSearchClientTests: XCTestCase {
    func testParsesJSONPSongAndArtistHits() throws {
        let jsonp = """
        ({
          "response":{"numFound":2,"start":0,"docs":[
              {"t":"1","m":"Legião Urbana","a":"Legião Urbana","d":"legiao-urbana","i":""},
              {"t":"2","m":"Tempo Perdido","a":"Legião Urbana","d":"legiao-urbana","u":"tempo-perdido","i":""}
          ]}
        })
        """
        let hits = try CifraClubSearchClient.parseResponse(Data(jsonp.utf8))
        XCTAssertEqual(hits.count, 2)
        XCTAssertEqual(hits[0].kind, .artist)
        XCTAssertEqual(hits[0].title, "Legião Urbana")
        XCTAssertEqual(hits[0].sourceURL.absoluteString, "https://www.cifraclub.com.br/legiao-urbana/")
        XCTAssertEqual(hits[1].kind, .song)
        XCTAssertEqual(hits[1].title, "Tempo Perdido")
        XCTAssertEqual(
            hits[1].sourceURL.absoluteString,
            "https://www.cifraclub.com.br/legiao-urbana/tempo-perdido/"
        )
    }
}
