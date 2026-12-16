import Foundation

public struct SpotifyClient: Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// Spotify `/search` rejects `q` above this decoded length (undocumented; historically 100).
    public static let maxSearchQueryLength = 100

    public static func searchQuery(title: String, artist: String) -> String {
        let cleanedTitle = sanitizeSearchComponent(title)
        let cleanedArtist = sanitizeSearchComponent(artist)

        // Reserve room for field prefixes: `track:` + ` artist:`.
        let overhead = 6 + (cleanedArtist.isEmpty ? 0 : 8)
        let budget = max(0, maxSearchQueryLength - overhead)

        var titlePart = cleanedTitle
        var artistPart = cleanedArtist

        if titlePart.count + artistPart.count > budget {
            // Keep artist when possible — it's usually the stronger disambiguator.
            let artistBudget = min(artistPart.count, max(16, budget / 3))
            artistPart = truncate(artistPart, maxLength: artistBudget)
            titlePart = truncate(titlePart, maxLength: max(0, budget - artistPart.count))
        }

        if artistPart.isEmpty {
            return truncate("track:\(titlePart)", maxLength: maxSearchQueryLength)
        }
        if titlePart.isEmpty {
            return truncate("artist:\(artistPart)", maxLength: maxSearchQueryLength)
        }
        return "track:\(titlePart) artist:\(artistPart)"
    }

    public func searchTrack(
        title: String,
        artist: String,
        accessToken: String
    ) async throws -> SpotifyTrack {
        let query = Self.searchQuery(title: title, artist: artist)
        var components = URLComponents(
            url: SpotifyConfig.apiBaseURL.appendingPathComponent("search"),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "type", value: "track"),
            URLQueryItem(name: "limit", value: "5"),
        ]
        guard let url = components.url else {
            throw SpotifyError.transport("URL de busca inválida.")
        }
        let data = try await authorizedData(url: url, method: "GET", accessToken: accessToken, body: nil)
        guard let track = Self.bestMatchingTrack(
            from: data,
            title: title,
            artist: artist
        ) else {
            throw SpotifyError.trackNotFound
        }
        return track
    }

    /// Artist profile image (largest available) for a name that matches the library artist.
    public func searchArtistImage(name: String, accessToken: String) async throws -> URL? {
        let cleaned = Self.sanitizeSearchComponent(name)
        guard !cleaned.isEmpty else { return nil }
        let query = Self.truncate("artist:\(cleaned)", maxLength: Self.maxSearchQueryLength)
        var components = URLComponents(
            url: SpotifyConfig.apiBaseURL.appendingPathComponent("search"),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "type", value: "artist"),
            URLQueryItem(name: "limit", value: "5"),
        ]
        guard let url = components.url else {
            throw SpotifyError.transport("URL de busca inválida.")
        }
        let data = try await authorizedData(url: url, method: "GET", accessToken: accessToken, body: nil)
        return Self.bestMatchingArtistImage(from: data, name: name)
    }

    /// Collapse whitespace / quotes that break field filters; keep the useful name.
    public static func sanitizeSearchComponent(_ value: String) -> String {
        var text = value
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.replacingOccurrences(of: "\"", with: "")
        // Field filters treat `:` specially; keep readable text without them.
        text = text.replacingOccurrences(of: ":", with: " ")
        text = text
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text
    }

    public static func truncate(_ value: String, maxLength: Int) -> String {
        guard maxLength > 0 else { return "" }
        guard value.count > maxLength else { return value }
        let end = value.index(value.startIndex, offsetBy: maxLength)
        return String(value[..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Prefer a track whose name/artist resemble the cifra metadata (limit > 1 after truncation).
    public static func bestMatchingTrack(
        from data: Data,
        title: String,
        artist: String
    ) -> SpotifyTrack? {
        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let tracks = root["tracks"] as? [String: Any],
            let items = tracks["items"] as? [[String: Any]],
            !items.isEmpty
        else { return nil }

        let parsed: [SpotifyTrack] = items.compactMap { item in
            guard
                let id = item["id"] as? String,
                let uri = item["uri"] as? String,
                let name = item["name"] as? String
            else { return nil }
            let artists = (item["artists"] as? [[String: Any]])?
                .compactMap { $0["name"] as? String }
                .joined(separator: ", ") ?? ""
            let images = (item["album"] as? [String: Any])?["images"] as? [[String: Any]]
            let artURL = images?
                .compactMap { $0["url"] as? String }
                .compactMap(URL.init(string:))
                .first
            let duration = item["duration_ms"] as? Int ?? 0
            return SpotifyTrack(
                id: id,
                uri: uri,
                name: name,
                artistName: artists,
                albumArtURL: artURL,
                durationMs: duration
            )
        }
        guard !parsed.isEmpty else { return nil }

        let wantTitle = SearchText.fold(sanitizeSearchComponent(title))
        let wantArtist = SearchText.fold(sanitizeSearchComponent(artist))

        let ranked = parsed.max { lhs, rhs in
            score(track: lhs, wantTitle: wantTitle, wantArtist: wantArtist)
                < score(track: rhs, wantTitle: wantTitle, wantArtist: wantArtist)
        }
        return ranked ?? parsed.first
    }

    private static func score(track: SpotifyTrack, wantTitle: String, wantArtist: String) -> Int {
        let gotTitle = SearchText.fold(track.name)
        let gotArtist = SearchText.fold(track.artistName)
        var value = 0
        if !wantTitle.isEmpty {
            if gotTitle == wantTitle { value += 50 }
            else if gotTitle.contains(wantTitle) || wantTitle.contains(gotTitle) { value += 30 }
            else if gotTitle.split(separator: " ").prefix(3).joined(separator: " ")
                == wantTitle.split(separator: " ").prefix(3).joined(separator: " ")
            {
                value += 15
            }
        }
        if !wantArtist.isEmpty {
            if gotArtist == wantArtist { value += 40 }
            else if gotArtist.contains(wantArtist) || wantArtist.contains(gotArtist) { value += 25 }
        }
        return value
    }

    public static func bestMatchingArtistImage(from data: Data, name: String) -> URL? {
        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let artists = root["artists"] as? [String: Any],
            let items = artists["items"] as? [[String: Any]],
            !items.isEmpty
        else { return nil }

        let want = SearchText.fold(sanitizeSearchComponent(name))
        var bestURL: URL?
        var bestScore = 0

        for item in items {
            guard let artistName = item["name"] as? String else { continue }
            let score = artistNameScore(got: artistName, want: want)
            guard score > bestScore else { continue }
            guard let imageURL = largestImageURL(from: item["images"] as? [[String: Any]]) else { continue }
            bestScore = score
            bestURL = imageURL
        }

        // Require at least a contains-match so a random first hit is not stored.
        return bestScore >= 25 ? bestURL : nil
    }

    private static func artistNameScore(got: String, want: String) -> Int {
        guard !want.isEmpty else { return 0 }
        let folded = SearchText.fold(got)
        if folded == want { return 40 }
        if folded.contains(want) || want.contains(folded) { return 25 }
        return 0
    }

    private static func largestImageURL(from images: [[String: Any]]?) -> URL? {
        guard let images, !images.isEmpty else { return nil }
        let ranked = images.max { lhs, rhs in
            (lhs["height"] as? Int ?? 0) < (rhs["height"] as? Int ?? 0)
        }
        guard let urlString = ranked?["url"] as? String else { return nil }
        return URL(string: urlString)
    }

    public func playbackState(accessToken: String) async throws -> SpotifyPlaybackState? {
        let url = SpotifyConfig.apiBaseURL.appendingPathComponent("me/player")
        do {
            let data = try await authorizedData(url: url, method: "GET", accessToken: accessToken, body: nil)
            if data.isEmpty { return nil }
            return Self.parsePlaybackState(from: data)
        } catch SpotifyError.httpStatus(204, _) {
            return nil
        } catch SpotifyError.httpStatus(404, _) {
            return nil
        }
    }

    public func listDevices(accessToken: String) async throws -> [SpotifyDevice] {
        let url = SpotifyConfig.apiBaseURL.appendingPathComponent("me/player/devices")
        let data = try await authorizedData(url: url, method: "GET", accessToken: accessToken, body: nil)
        return Self.parseDevices(from: data)
    }

    public func play(
        uri: String,
        positionMs: Int = 0,
        deviceID: String? = nil,
        accessToken: String
    ) async throws {
        let url = try playURL(deviceID: deviceID)
        let body = try JSONSerialization.data(
            withJSONObject: [
                "uris": [uri],
                "position_ms": max(0, positionMs),
            ]
        )
        try await authorizedVoid(url: url, method: "PUT", accessToken: accessToken, body: body)
    }

    public func resume(deviceID: String? = nil, accessToken: String) async throws {
        let url = try playURL(deviceID: deviceID)
        try await authorizedVoid(url: url, method: "PUT", accessToken: accessToken, body: nil)
    }

    /// Transfer Connect to `device` (waking it if idle), then start `uri` there.
    public func startTrack(
        uri: String,
        positionMs: Int = 0,
        on device: SpotifyDevice,
        accessToken: String
    ) async throws {
        if !device.isActive {
            do {
                try await transferPlayback(to: device.id, play: true, accessToken: accessToken)
                try await Task.sleep(for: .milliseconds(450))
            } catch {
                // Still try play with device_id; Connect transfer 404s on idle desktop.
            }
        }
        do {
            try await play(
                uri: uri,
                positionMs: positionMs,
                deviceID: device.id,
                accessToken: accessToken
            )
        } catch SpotifyError.noActiveDevice {
            try await transferPlayback(to: device.id, play: true, accessToken: accessToken)
            try await Task.sleep(for: .milliseconds(500))
            try await play(
                uri: uri,
                positionMs: positionMs,
                deviceID: device.id,
                accessToken: accessToken
            )
        }
    }

    public func pause(deviceID: String? = nil, accessToken: String) async throws {
        let url = try playerCommandURL(path: "me/player/pause", deviceID: deviceID)
        try await authorizedVoid(url: url, method: "PUT", accessToken: accessToken, body: nil)
    }

    public func seek(positionMs: Int, deviceID: String? = nil, accessToken: String) async throws {
        let url = try playerCommandURL(
            path: "me/player/seek",
            deviceID: deviceID,
            extra: [URLQueryItem(name: "position_ms", value: String(max(0, positionMs)))]
        )
        try await authorizedVoid(url: url, method: "PUT", accessToken: accessToken, body: nil)
    }

    public func transferPlayback(to deviceID: String, play: Bool, accessToken: String) async throws {
        let url = SpotifyConfig.apiBaseURL.appendingPathComponent("me/player")
        let body = try JSONSerialization.data(
            withJSONObject: [
                "device_ids": [deviceID],
                "play": play,
            ]
        )
        try await authorizedVoid(url: url, method: "PUT", accessToken: accessToken, body: body)
    }

    /// Prefer the active device; otherwise the first unrestricted Connect target.
    public static func preferredDevice(
        in devices: [SpotifyDevice],
        preferringType: String? = nil
    ) -> SpotifyDevice? {
        resolvePlaybackDevice(in: devices, preferringType: preferringType)
    }

    /// Picks the device this app should always use: pinned id/name, then this machine, never a Web Player.
    public static func resolvePlaybackDevice(
        in devices: [SpotifyDevice],
        pinnedID: String? = nil,
        pinnedName: String? = nil,
        preferringType: String? = nil,
        preferringName: String? = nil
    ) -> SpotifyDevice? {
        let usable = devices.filter(\.canAcceptPlayback)

        if let pinnedID,
           let match = usable.first(where: { $0.id == pinnedID && !$0.isLikelyWebPlayer })
        {
            return match
        }
        if let pinnedName, !pinnedName.isEmpty,
           let match = usable.first(where: { namesMatch($0.name, pinnedName) })
        {
            return match
        }

        var pool = usable
        if let preferringType, !preferringType.isEmpty {
            pool = usable.filter { $0.type.caseInsensitiveCompare(preferringType) == .orderedSame }
        }

        let native = pool.filter { !$0.isLikelyWebPlayer }
        if preferringType?.caseInsensitiveCompare("Computer") == .orderedSame {
            if !native.isEmpty {
                pool = native
            } else {
                // Desktop sometimes uses a type other than Computer; never fall back to the phone.
                pool = usable.filter {
                    !$0.isLikelyWebPlayer
                        && $0.type.caseInsensitiveCompare("Smartphone") != .orderedSame
                }
            }
        } else if !native.isEmpty {
            pool = native
        }

        if let preferringName, !preferringName.isEmpty,
           let match = pool.first(where: { namesMatch($0.name, preferringName) })
        {
            return match
        }

        return pool.first(where: \.isActive) ?? pool.first
    }

    public static func mergeDevices(_ listed: [SpotifyDevice], player: SpotifyDevice?) -> [SpotifyDevice] {
        guard let player, !player.id.isEmpty else { return listed }
        if listed.contains(where: { $0.id == player.id }) { return listed }
        return listed + [player]
    }

    /// Connect `/play` is accepted before the player actually starts. Ignore paused/empty
    /// polls for a few seconds so the local timer is not reset by stale state.
    public static let playbackConfirmGrace: TimeInterval = 4

    public static func shouldApplyPolledState(
        _ state: SpotifyPlaybackState?,
        expectingURI: String?,
        expectingDeviceID: String? = nil,
        playIssuedAt: Date?,
        now: Date = Date()
    ) -> Bool {
        guard let playIssuedAt, now.timeIntervalSince(playIssuedAt) < playbackConfirmGrace else {
            return true
        }
        guard let state, state.isPlaying else { return false }
        if let expectingURI, let uri = state.trackURI, uri != expectingURI {
            return false
        }
        if let expectingDeviceID, let id = state.deviceID, id != expectingDeviceID {
            return false
        }
        return true
    }

    private static func namesMatch(_ lhs: String, _ rhs: String) -> Bool {
        let a = lhs.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let b = rhs.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !a.isEmpty, !b.isEmpty else { return false }
        return a == b || a.contains(b) || b.contains(a)
    }

    // MARK: - Parsing (testable)

    public static func parseFirstTrack(from data: Data) -> SpotifyTrack? {
        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let tracks = root["tracks"] as? [String: Any],
            let items = tracks["items"] as? [[String: Any]],
            let first = items.first,
            let id = first["id"] as? String,
            let uri = first["uri"] as? String,
            let name = first["name"] as? String
        else { return nil }

        let artists = (first["artists"] as? [[String: Any]])?
            .compactMap { $0["name"] as? String }
            .joined(separator: ", ") ?? ""
        let images = (first["album"] as? [String: Any])?["images"] as? [[String: Any]]
        let artURL = images?
            .compactMap { $0["url"] as? String }
            .compactMap(URL.init(string:))
            .first
        let duration = first["duration_ms"] as? Int ?? 0
        return SpotifyTrack(
            id: id,
            uri: uri,
            name: name,
            artistName: artists,
            albumArtURL: artURL,
            durationMs: duration
        )
    }

    public static func parsePlaybackState(from data: Data) -> SpotifyPlaybackState? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let isPlaying = root["is_playing"] as? Bool ?? false
        let progress = root["progress_ms"] as? Int ?? 0
        let uri = (root["item"] as? [String: Any])?["uri"] as? String
        let parsedDevice = parseDevice(from: root["device"] as? [String: Any])
        return SpotifyPlaybackState(
            isPlaying: isPlaying,
            trackURI: uri,
            progressMs: progress,
            deviceID: parsedDevice?.id,
            device: parsedDevice,
            isPrivateSession: parsedDevice?.isPrivateSession ?? false
        )
    }

    public static func parseDevices(from data: Data) -> [SpotifyDevice] {
        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let devices = root["devices"] as? [[String: Any]]
        else { return [] }

        return devices.compactMap { parseDevice(from: $0) }
    }

    public static func parseDevice(from item: [String: Any]?) -> SpotifyDevice? {
        guard
            let item,
            let id = item["id"] as? String,
            !id.isEmpty,
            let name = item["name"] as? String
        else { return nil }
        return SpotifyDevice(
            id: id,
            name: name,
            type: item["type"] as? String ?? "Unknown",
            isActive: item["is_active"] as? Bool ?? false,
            isRestricted: item["is_restricted"] as? Bool ?? false,
            isPrivateSession: item["is_private_session"] as? Bool ?? false
        )
    }

    private func playURL(deviceID: String?) throws -> URL {
        try playerCommandURL(path: "me/player/play", deviceID: deviceID)
    }

    private func playerCommandURL(
        path: String,
        deviceID: String?,
        extra: [URLQueryItem] = []
    ) throws -> URL {
        let base = SpotifyConfig.apiBaseURL.appendingPathComponent(path)
        var items = extra
        if let deviceID, !deviceID.isEmpty {
            items.append(URLQueryItem(name: "device_id", value: deviceID))
        }
        guard !items.isEmpty else { return base }
        var components = URLComponents(url: base, resolvingAgainstBaseURL: false)!
        components.queryItems = items
        guard let url = components.url else {
            throw SpotifyError.transport("URL de reprodução inválida.")
        }
        return url
    }

    // MARK: - HTTP

    private func authorizedData(
        url: URL,
        method: String,
        accessToken: String,
        body: Data?
    ) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        } else if method == "PUT" || method == "POST" {
            // Spotify rejects body-less player PUTs without Content-Length (HTTP 411).
            request.httpBody = Data()
            request.setValue("0", forHTTPHeaderField: "Content-Length")
        }
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw SpotifyError.transport(error.localizedDescription)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 204 { return Data() }
        if !(200...299).contains(status) {
            try throwMappedHTTP(status: status, data: data)
        }
        return data
    }

    private func authorizedVoid(
        url: URL,
        method: String,
        accessToken: String,
        body: Data?
    ) async throws {
        _ = try await authorizedData(url: url, method: method, accessToken: accessToken, body: body)
    }

    private func throwMappedHTTP(status: Int, data: Data) throws -> Never {
        let body = String(data: data, encoding: .utf8)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let errorObj = json?["error"] as? [String: Any]
        let reason = (errorObj?["reason"] as? String) ?? ""
        let message = (errorObj?["message"] as? String) ?? body ?? ""
        if status == 403 {
            if message.localizedCaseInsensitiveContains("premium")
                || reason.localizedCaseInsensitiveContains("PREMIUM_REQUIRED")
            {
                throw SpotifyError.premiumRequired
            }
            if message.localizedCaseInsensitiveContains("private")
                || reason.localizedCaseInsensitiveContains("PRIVATE_SESSION")
            {
                throw SpotifyError.privateSession
            }
        }
        if status == 404 {
            throw SpotifyError.noActiveDevice
        }
        throw SpotifyError.httpStatus(status, body)
    }
}
