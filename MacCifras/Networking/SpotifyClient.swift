import Foundation

public struct SpotifyClient: Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public static func searchQuery(title: String, artist: String) -> String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let a = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        return "track:\(t) artist:\(a)"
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
            URLQueryItem(name: "limit", value: "1"),
        ]
        guard let url = components.url else {
            throw SpotifyError.transport("URL de busca inválida.")
        }
        let data = try await authorizedData(url: url, method: "GET", accessToken: accessToken, body: nil)
        guard let track = Self.parseFirstTrack(from: data) else {
            throw SpotifyError.trackNotFound
        }
        return track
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

    public func play(uri: String, deviceID: String? = nil, accessToken: String) async throws {
        let url = try playURL(deviceID: deviceID)
        let body = try JSONSerialization.data(withJSONObject: ["uris": [uri]])
        try await authorizedVoid(url: url, method: "PUT", accessToken: accessToken, body: body)
    }

    public func resume(deviceID: String? = nil, accessToken: String) async throws {
        let url = try playURL(deviceID: deviceID)
        try await authorizedVoid(url: url, method: "PUT", accessToken: accessToken, body: nil)
    }

    public func pause(accessToken: String) async throws {
        let url = SpotifyConfig.apiBaseURL.appendingPathComponent("me/player/pause")
        try await authorizedVoid(url: url, method: "PUT", accessToken: accessToken, body: nil)
    }

    public func seek(positionMs: Int, accessToken: String) async throws {
        var components = URLComponents(
            url: SpotifyConfig.apiBaseURL.appendingPathComponent("me/player/seek"),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = [
            URLQueryItem(name: "position_ms", value: String(max(0, positionMs))),
        ]
        guard let url = components.url else {
            throw SpotifyError.transport("URL de seek inválida.")
        }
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
    public static func preferredDevice(in devices: [SpotifyDevice]) -> SpotifyDevice? {
        let usable = devices.filter(\.canAcceptPlayback)
        return usable.first(where: \.isActive) ?? usable.first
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
        return SpotifyPlaybackState(isPlaying: isPlaying, trackURI: uri, progressMs: progress)
    }

    public static func parseDevices(from data: Data) -> [SpotifyDevice] {
        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let devices = root["devices"] as? [[String: Any]]
        else { return [] }

        return devices.compactMap { item in
            guard
                let id = item["id"] as? String,
                let name = item["name"] as? String
            else { return nil }
            return SpotifyDevice(
                id: id,
                name: name,
                type: item["type"] as? String ?? "Unknown",
                isActive: item["is_active"] as? Bool ?? false,
                isRestricted: item["is_restricted"] as? Bool ?? false
            )
        }
    }

    private func playURL(deviceID: String?) throws -> URL {
        let base = SpotifyConfig.apiBaseURL.appendingPathComponent("me/player/play")
        guard let deviceID, !deviceID.isEmpty else { return base }
        var components = URLComponents(url: base, resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "device_id", value: deviceID)]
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
        if status == 403 {
            if body?.localizedCaseInsensitiveContains("premium") == true
                || body?.localizedCaseInsensitiveContains("PREMIUM_REQUIRED") == true
            {
                throw SpotifyError.premiumRequired
            }
        }
        if status == 404 {
            throw SpotifyError.noActiveDevice
        }
        throw SpotifyError.httpStatus(status, body)
    }
}
