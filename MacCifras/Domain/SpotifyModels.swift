import Foundation

public struct SpotifyTrack: Identifiable, Hashable, Sendable {
    public let id: String
    public let uri: String
    public let name: String
    public let artistName: String
    public let albumArtURL: URL?
    public let durationMs: Int

    public init(
        id: String,
        uri: String,
        name: String,
        artistName: String,
        albumArtURL: URL?,
        durationMs: Int
    ) {
        self.id = id
        self.uri = uri
        self.name = name
        self.artistName = artistName
        self.albumArtURL = albumArtURL
        self.durationMs = durationMs
    }
}

public struct SpotifyPlaybackState: Hashable, Sendable {
    public var isPlaying: Bool
    public var trackURI: String?
    public var progressMs: Int
    public var deviceID: String?
    public var device: SpotifyDevice?
    public var isPrivateSession: Bool

    public init(
        isPlaying: Bool,
        trackURI: String? = nil,
        progressMs: Int = 0,
        deviceID: String? = nil,
        device: SpotifyDevice? = nil,
        isPrivateSession: Bool = false
    ) {
        self.isPlaying = isPlaying
        self.trackURI = trackURI
        self.progressMs = progressMs
        self.deviceID = deviceID ?? device?.id
        self.device = device
        self.isPrivateSession = isPrivateSession
    }
}

public struct SpotifyDevice: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let type: String
    public let isActive: Bool
    public let isRestricted: Bool
    public let isPrivateSession: Bool

    public init(
        id: String,
        name: String,
        type: String,
        isActive: Bool,
        isRestricted: Bool,
        isPrivateSession: Bool = false
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.isActive = isActive
        self.isRestricted = isRestricted
        self.isPrivateSession = isPrivateSession
    }

    public var canAcceptPlayback: Bool {
        !isRestricted && !isPrivateSession
    }

    /// Browser Connect targets are typed as Computer and steal play from the desktop app.
    public var isLikelyWebPlayer: Bool {
        let n = name.lowercased()
        return n.contains("web player") || n.contains("spotify web")
    }

    public var isComputer: Bool {
        type.caseInsensitiveCompare("Computer") == .orderedSame
    }
}

public struct SpotifyTokenSet: Hashable, Sendable {
    public var accessToken: String
    public var refreshToken: String
    public var expiresAt: Date

    public init(accessToken: String, refreshToken: String, expiresAt: Date) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
    }

    public var isExpired: Bool {
        Date().addingTimeInterval(60) >= expiresAt
    }
}

public enum SpotifyError: LocalizedError, Sendable, Equatable {
    case missingClientID
    case notAuthorized
    case authorizationDenied
    case invalidCallback
    case tokenExchangeFailed(String)
    case httpStatus(Int, String?)
    case noActiveDevice
    case playbackDidNotStart
    case premiumRequired
    case privateSession
    case trackNotFound
    case transport(String)

    public var errorDescription: String? {
        switch self {
        case .missingClientID:
            return "Informe o Client ID do app Spotify (Dashboard → Settings)."
        case .notAuthorized:
            return "Conecte sua conta Spotify para tocar a música."
        case .authorizationDenied:
            return "Autorização Spotify cancelada."
        case .invalidCallback:
            return "Callback Spotify inválido."
        case .tokenExchangeFailed(let detail):
            return "Falha ao obter token Spotify: \(detail)"
        case .httpStatus(let code, let body):
            if code == 401 { return "Sessão Spotify expirada. Conecte de novo." }
            if code == 403 { return "Spotify Premium é necessário para controlar a reprodução." }
            if code == 404 { return "Abra o app Spotify neste Mac (ou no celular) e tente de novo." }
            if code == 400,
               body?.localizedCaseInsensitiveContains("maximum length") == true
                || body?.localizedCaseInsensitiveContains("Query exceeds") == true
            {
                return "Não consegui buscar essa música no Spotify (nome muito longo)."
            }
            if code == 400 {
                return "Busca Spotify inválida. Tente de novo."
            }
            return body.map { "Erro Spotify HTTP \(code): \($0)" } ?? "Erro Spotify HTTP \(code)."
        case .noActiveDevice:
            return "Abra o app Spotify neste Mac (ou no celular) e tente de novo."
        case .playbackDidNotStart:
            return "O Spotify está aberto, mas o Connect não iniciou. Dê play uma vez no Spotify e tente de novo."
        case .premiumRequired:
            return "Spotify Premium é necessário para controlar a reprodução."
        case .privateSession:
            return "Desative a sessão privada no Spotify para controlar a reprodução."
        case .trackNotFound:
            return "Não achei essa música no Spotify."
        case .transport(let message):
            return message
        }
    }
}
