import Foundation

public struct PartituraVersion: Identifiable, Equatable, Hashable, Sendable {
    public var id: Int
    public var name: String
    public var fileName: String
    public var downloadURL: URL

    public init(id: Int, name: String, fileName: String, downloadURL: URL) {
        self.id = id
        self.name = name
        self.fileName = fileName
        self.downloadURL = downloadURL
    }
}

public enum PartituraCatalog {
    /// Guitar Pro page for a cifra URL (`/artist/song/` or a version under it).
    public static func pageURL(for songURL: URL) -> URL? {
        var parts = songURL.path.split(separator: "/").map(String.init)
        if let last = parts.last, versionTokens.contains(last.lowercased()) {
            parts.removeLast()
        }
        guard parts.count >= 2 else { return nil }
        let path = "/" + parts.prefix(2).joined(separator: "/") + "/guitarpro/"
        var components = URLComponents(url: songURL, resolvingAgainstBaseURL: false)
        components?.path = path
        components?.query = nil
        components?.fragment = nil
        return components?.url
    }

    /// Download cards on a Cifra Club guitarpro page, principal files first.
    public static func versions(in html: String) -> [PartituraVersion] {
        let pattern = #"href="([^"]*gp_partitura_download\.php\?[^"]+)"[\s\S]{0,2500}?--lineClamp:1">([^<]+)</p>"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(html.startIndex..., in: html)
        var found: [PartituraVersion] = []
        regex.enumerateMatches(in: html, range: range) { match, _, _ in
            guard let match,
                  match.numberOfRanges > 2,
                  let hrefRange = Range(match.range(at: 1), in: html),
                  let nameRange = Range(match.range(at: 2), in: html)
            else { return }
            let href = html[hrefRange].replacingOccurrences(of: "&amp;", with: "&")
            guard let url = URL(string: href),
                  let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  let fileName = queryItem("arq", in: components),
                  let idText = queryItem("c", in: components),
                  let id = Int(idText)
            else { return }
            let name = String(html[nameRange])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return }
            found.append(PartituraVersion(id: id, name: name, fileName: fileName, downloadURL: url))
        }
        return found.enumerated()
            .sorted { lhs, rhs in
                let left = rank(lhs.element.fileName)
                let right = rank(rhs.element.fileName)
                if left != right { return left < right }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    private static let versionTokens: Set<String> = [
        "simplificada", "baixo", "tabs-baixo", "bass",
        "bateria", "tabs-bateria", "drums",
        "guitarpro", "partituras", "tabspro",
    ]

    /// Guitar Pro 6 and 7 files sort after the versions this app can draw.
    private static func rank(_ fileName: String) -> Int {
        let name = fileName.lowercased()
        if name.hasSuffix(".gpx") || name.hasSuffix(".gp") { return 1 }
        return 0
    }

    private static func queryItem(_ name: String, in components: URLComponents) -> String? {
        components.queryItems?.first { $0.name == name }?.value
    }
}

public struct CifraClubPartituraClient: Sendable {
    private let session: URLSession
    private let pageClient: CifraClubClient

    public init(session: URLSession = .shared) {
        self.session = session
        self.pageClient = CifraClubClient(session: session)
    }

    public func fetchVersions(songURL: URL) async throws -> [PartituraVersion] {
        guard let page = PartituraCatalog.pageURL(for: songURL) else { return [] }
        let html = try await pageClient.fetchHTML(from: page.absoluteString).html
        return PartituraCatalog.versions(in: html)
    }

    public func download(_ version: PartituraVersion, referer: URL) async throws -> Data {
        var request = URLRequest(url: version.downloadURL)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue(referer.absoluteString, forHTTPHeaderField: "Referer")
        request.timeoutInterval = 30
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw CifraClubClientError.httpStatus(http.statusCode)
        }
        guard !data.isEmpty, data.count < 20_000_000 else {
            throw CifraClubClientError.emptyBody
        }
        return data
    }
}
