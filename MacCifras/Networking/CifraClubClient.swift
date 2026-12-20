import Foundation

public enum CifraClubClientError: LocalizedError, Sendable {
    case invalidURL
    case unsupportedHost
    case httpStatus(Int)
    case emptyBody
    case transport(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "URL inválida."
        case .unsupportedHost:
            return "Use um link do Cifra Club (cifraclub.com.br)."
        case .httpStatus(let code):
            return "O Cifra Club respondeu com erro HTTP \(code)."
        case .emptyBody:
            return "A página veio vazia."
        case .transport(let message):
            return message
        }
    }
}

public struct CifraClubClient: Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// Validates and normalizes a pasted Cifra Club URL for fetching.
    public static func normalizeURL(from raw: String) throws -> URL {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed) else {
            throw CifraClubClientError.invalidURL
        }

        if components.scheme == nil {
            components = URLComponents(string: "https://\(trimmed)") ?? components
        }

        guard let host = components.host?.lowercased() else {
            throw CifraClubClientError.invalidURL
        }

        let allowed = host == "cifraclub.com.br"
            || host == "www.cifraclub.com.br"
            || host == "cifraclub.com"
            || host == "www.cifraclub.com"
        guard allowed else {
            throw CifraClubClientError.unsupportedHost
        }

        // Fragment/hash is client-side only; drop for the GET.
        components.fragment = nil
        // Keep path; strip noisy query if present.
        components.query = nil

        var path = components.path
        if path.isEmpty {
            path = "/"
        }
        if !path.hasSuffix("/") {
            // Prefer trailing slash like the site canonical URLs.
            // Keep .html endings as-is.
            if !path.contains(".") {
                path += "/"
            }
        }
        components.path = path

        guard let url = components.url else {
            throw CifraClubClientError.invalidURL
        }
        return url
    }

    public func fetchHTML(from rawURL: String) async throws -> (html: String, url: URL) {
        let url = try Self.normalizeURL(from: rawURL)
        return try await fetchHTML(url: url)
    }

    /// Fetches an already-built Cifra Club URL, preserving its query (e.g. catalog pagination).
    public func fetchHTML(url: URL) async throws -> (html: String, url: URL) {
        guard let host = url.host?.lowercased(),
              host == "cifraclub.com.br" || host == "www.cifraclub.com.br"
                || host == "cifraclub.com" || host == "www.cifraclub.com"
        else {
            throw CifraClubClientError.unsupportedHost
        }
        var request = URLRequest(url: url)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("pt-BR,pt;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 30

        do {
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw CifraClubClientError.httpStatus(http.statusCode)
            }
            guard let html = String(data: data, encoding: .utf8)
                    ?? String(data: data, encoding: .isoLatin1),
                  !html.isEmpty
            else {
                throw CifraClubClientError.emptyBody
            }
            return (html, url)
        } catch let error as CifraClubClientError {
            throw error
        } catch {
            throw CifraClubClientError.transport(error.localizedDescription)
        }
    }
}
