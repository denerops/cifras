import Foundation

/// Hit from the public Cifra Club Solr index (`solr.sscdn.co`).
public struct CifraClubSearchHit: Identifiable, Hashable, Sendable {
    public enum Kind: String, Sendable {
        case artist
        case song
    }

    public var id: String { sourceURL.absoluteString }

    public let kind: Kind
    public let title: String
    public let artistName: String
    public let sourceURL: URL
    public let imagePath: String?

    public init(
        kind: Kind,
        title: String,
        artistName: String,
        sourceURL: URL,
        imagePath: String? = nil
    ) {
        self.kind = kind
        self.title = title
        self.artistName = artistName
        self.sourceURL = sourceURL
        self.imagePath = imagePath
    }

    public var imageURL: URL? {
        guard let imagePath, !imagePath.isEmpty else { return nil }
        if imagePath.hasPrefix("http") {
            return URL(string: imagePath)
        }
        return URL(string: "https://akamai.sscdn.co/letras/250x250/fotos/\(imagePath)")
    }
}

public enum CifraClubSearchClientError: LocalizedError, Sendable {
    case invalidQuery
    case httpStatus(Int)
    case decode

    public var errorDescription: String? {
        switch self {
        case .invalidQuery:
            return "Busca inválida."
        case .httpStatus(let code):
            return "A busca do Cifra Club falhou (HTTP \(code))."
        case .decode:
            return "Não consegui ler o resultado da busca."
        }
    }
}

/// Searches songs and artists on Cifra Club via their public Solr endpoint.
public struct CifraClubSearchClient: Sendable {
    public static let endpoint = URL(string: "https://solr.sscdn.co/cc/h2/")!

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func search(query: String, limit: Int = 12) async throws -> [CifraClubSearchHit] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { throw CifraClubSearchClientError.invalidQuery }

        var components = URLComponents(url: Self.endpoint, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "q", value: trimmed),
            URLQueryItem(name: "start", value: "0"),
            URLQueryItem(name: "rows", value: String(max(1, min(limit, 30)))),
        ]
        guard let url = components.url else { throw CifraClubSearchClientError.invalidQuery }

        var request = URLRequest(url: url)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        request.timeoutInterval = 15

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw CifraClubSearchClientError.httpStatus(http.statusCode)
        }

        return try Self.parseResponse(data)
    }

    /// Parses JSONP (`({...})`) or plain JSON Solr payloads.
    public static func parseResponse(_ data: Data) throws -> [CifraClubSearchHit] {
        var text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
            ?? ""
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("(") {
            text.removeFirst()
        }
        if text.hasSuffix(")") {
            text.removeLast()
        }
        guard let jsonData = text.data(using: .utf8),
              let root = try JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
              let response = root["response"] as? [String: Any],
              let docs = response["docs"] as? [[String: Any]]
        else {
            throw CifraClubSearchClientError.decode
        }

        return docs.compactMap(hit(from:))
    }

    private static func hit(from doc: [String: Any]) -> CifraClubSearchHit? {
        let type = stringValue(doc["t"])
        let slug = stringValue(doc["d"])
        guard !slug.isEmpty else { return nil }

        let title = stringValue(doc["m"])
        let artist = stringValue(doc["a"]).isEmpty ? title : stringValue(doc["a"])
        let image = stringValue(doc["i"])
        let imagePath = image.isEmpty ? nil : image

        if type == "1" {
            guard let url = URL(string: "https://www.cifraclub.com.br/\(slug)/") else { return nil }
            return CifraClubSearchHit(
                kind: .artist,
                title: title.isEmpty ? artist : title,
                artistName: artist,
                sourceURL: url,
                imagePath: imagePath
            )
        }

        let songSlug = stringValue(doc["u"])
        guard !songSlug.isEmpty,
              let url = URL(string: "https://www.cifraclub.com.br/\(slug)/\(songSlug)/")
        else { return nil }

        return CifraClubSearchHit(
            kind: .song,
            title: title.isEmpty ? songSlug : title,
            artistName: artist,
            sourceURL: url,
            imagePath: imagePath
        )
    }

    private static func stringValue(_ value: Any?) -> String {
        switch value {
        case let string as String:
            return string
        case let number as NSNumber:
            return number.stringValue
        default:
            return ""
        }
    }
}
