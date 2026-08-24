import XCTest
@testable import MacCifrasCore

final class SpotifyClientTests: XCTestCase {
    func testSearchQueryCombinesTrackAndArtist() {
        let query = SpotifyClient.searchQuery(title: "Wonderwall", artist: "Oasis")
        XCTAssertEqual(query, "track:Wonderwall artist:Oasis")
    }

    func testSearchQueryRespectsMaxLength() {
        let longTitle = String(repeating: "a", count: 120)
        let longArtist = String(repeating: "b", count: 80)
        let query = SpotifyClient.searchQuery(title: longTitle, artist: longArtist)
        XCTAssertLessThanOrEqual(query.count, SpotifyClient.maxSearchQueryLength)
        XCTAssertTrue(query.hasPrefix("track:"))
        XCTAssertTrue(query.contains(" artist:"))
    }

    func testSearchQuerySanitizesWhitespaceAndColons() {
        let query = SpotifyClient.searchQuery(
            title: "  Foo:\nBar  ",
            artist: "  The \"Band\"  "
        )
        XCTAssertEqual(query, "track:Foo Bar artist:The Band")
    }

    func testBestMatchingTrackPrefersTitleArtist() throws {
        let json = """
        {
          "tracks": {
            "items": [
              {
                "id": "other",
                "uri": "spotify:track:other",
                "name": "Wonderwall (Live)",
                "duration_ms": 100,
                "artists": [{"name": "Cover Band"}],
                "album": { "images": [] }
              },
              {
                "id": "1q8E1Lf0U7hmJrGSJoSQ0v",
                "uri": "spotify:track:1q8E1Lf0U7hmJrGSJoSQ0v",
                "name": "Wonderwall",
                "duration_ms": 258906,
                "artists": [{"name": "Oasis"}],
                "album": { "images": [] }
              }
            ]
          }
        }
        """.data(using: .utf8)!

        let track = try XCTUnwrap(
            SpotifyClient.bestMatchingTrack(from: json, title: "Wonderwall", artist: "Oasis")
        )
        XCTAssertEqual(track.id, "1q8E1Lf0U7hmJrGSJoSQ0v")
    }

    func testCodeChallengeIsDeterministicS256() {
        let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
        let challenge = SpotifyAuthSession.codeChallenge(for: verifier)
        // RFC 7636 appendix B example (base64url of SHA256).
        XCTAssertEqual(challenge, "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    func testParseFirstTrackFromSearchJSON() throws {
        let json = """
        {
          "tracks": {
            "items": [
              {
                "id": "1q8E1Lf0U7hmJrGSJoSQ0v",
                "uri": "spotify:track:1q8E1Lf0U7hmJrGSJoSQ0v",
                "name": "Wonderwall",
                "duration_ms": 258906,
                "artists": [{"name": "Oasis"}],
                "album": {
                  "images": [
                    {"url": "https://i.scdn.co/image/ab67616d0000b273abc", "height": 640, "width": 640}
                  ]
                }
              }
            ]
          }
        }
        """.data(using: .utf8)!

        let track = try XCTUnwrap(SpotifyClient.parseFirstTrack(from: json))
        XCTAssertEqual(track.id, "1q8E1Lf0U7hmJrGSJoSQ0v")
        XCTAssertEqual(track.uri, "spotify:track:1q8E1Lf0U7hmJrGSJoSQ0v")
        XCTAssertEqual(track.name, "Wonderwall")
        XCTAssertEqual(track.artistName, "Oasis")
        XCTAssertEqual(track.durationMs, 258906)
        XCTAssertEqual(
            track.albumArtURL?.absoluteString,
            "https://i.scdn.co/image/ab67616d0000b273abc"
        )
    }

    func testParseCallbackExtractsCodeAndState() throws {
        let url = URL(string: "maccifras://spotify/callback?code=AUTHCODE&state=xyz")!
        let parsed = try SpotifyAuthSession.parseCallback(url)
        XCTAssertEqual(parsed.code, "AUTHCODE")
        XCTAssertEqual(parsed.state, "xyz")
    }

    func testParsePlaybackState() throws {
        let json = """
        {
          "is_playing": true,
          "progress_ms": 1200,
          "item": { "uri": "spotify:track:1q8E1Lf0U7hmJrGSJoSQ0v" }
        }
        """.data(using: .utf8)!
        let state = try XCTUnwrap(SpotifyClient.parsePlaybackState(from: json))
        XCTAssertTrue(state.isPlaying)
        XCTAssertEqual(state.progressMs, 1200)
        XCTAssertEqual(state.trackURI, "spotify:track:1q8E1Lf0U7hmJrGSJoSQ0v")
    }

    func testParseDevicesAndPreferredSelection() throws {
        let json = """
        {
          "devices": [
            {
              "id": "restricted",
              "name": "TV",
              "type": "TV",
              "is_active": false,
              "is_restricted": true
            },
            {
              "id": "mac",
              "name": "MacBook",
              "type": "Computer",
              "is_active": false,
              "is_restricted": false
            },
            {
              "id": "phone",
              "name": "iPhone",
              "type": "Smartphone",
              "is_active": true,
              "is_restricted": false
            }
          ]
        }
        """.data(using: .utf8)!

        let devices = SpotifyClient.parseDevices(from: json)
        XCTAssertEqual(devices.count, 3)
        let preferred = try XCTUnwrap(SpotifyClient.preferredDevice(in: devices))
        XCTAssertEqual(preferred.id, "phone")
        XCTAssertEqual(preferred.name, "iPhone")
    }

    func testPreferredDeviceFallsBackToFirstUsable() {
        let devices = [
            SpotifyDevice(id: "a", name: "A", type: "Computer", isActive: false, isRestricted: true),
            SpotifyDevice(id: "b", name: "B", type: "Computer", isActive: false, isRestricted: false),
        ]
        XCTAssertEqual(SpotifyClient.preferredDevice(in: devices)?.id, "b")
        XCTAssertNil(SpotifyClient.preferredDevice(in: []))
    }

    func testBestMatchingArtistImagePrefersExactName() throws {
        let json = """
        {
          "artists": {
            "items": [
              {
                "name": "Oasis Tribute",
                "images": [{"url": "https://i.scdn.co/image/wrong", "height": 640}]
              },
              {
                "name": "Oasis",
                "images": [
                  {"url": "https://i.scdn.co/image/small", "height": 160},
                  {"url": "https://i.scdn.co/image/cover", "height": 640}
                ]
              }
            ]
          }
        }
        """.data(using: .utf8)!

        let url = try XCTUnwrap(SpotifyClient.bestMatchingArtistImage(from: json, name: "Oasis"))
        XCTAssertEqual(url.absoluteString, "https://i.scdn.co/image/cover")
    }

    func testBestMatchingArtistImageRejectsUnrelatedHit() {
        let json = """
        {
          "artists": {
            "items": [
              {
                "name": "Totally Different Band",
                "images": [{"url": "https://i.scdn.co/image/nope", "height": 640}]
              }
            ]
          }
        }
        """.data(using: .utf8)!

        XCTAssertNil(SpotifyClient.bestMatchingArtistImage(from: json, name: "Legião Urbana"))
    }
}
