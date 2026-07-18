import Foundation

enum IncomingURLParser {
    /// Spotify OAuth redirect: `maccifras://spotify/callback?code=...&state=...`
    static func isSpotifyCallback(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "maccifras" else { return false }
        let host = url.host?.lowercased() ?? ""
        if host == "spotify" {
            return url.path == "/callback" || url.path.hasPrefix("/callback")
        }
        // Some stacks flatten to maccifras:///spotify/callback
        return url.path.lowercased().contains("spotify/callback")
    }

    /// Accepts `maccifras://open?url=...` or a direct Cifra Club http(s) URL.
    static func cifraURLString(from url: URL) -> String? {
        if isSpotifyCallback(url) { return nil }

        if let scheme = url.scheme?.lowercased(), scheme == "maccifras" {
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let value = components.queryItems?.first(where: { $0.name == "url" })?.value,
               !value.isEmpty
            {
                return value
            }

            // Support maccifras:https://www.cifraclub.com.br/...
            let absolute = url.absoluteString
            if let range = absolute.range(of: "https://") ?? absolute.range(of: "http://") {
                return String(absolute[range.lowerBound...])
            }
            return nil
        }

        let host = url.host?.lowercased() ?? ""
        if host.contains("cifraclub.com") {
            return url.absoluteString
        }
        return nil
    }
}
