import Foundation

/// Which Cifra Club chart a song URL points at.
/// The version is the path segment after `/{artist}/{song}/`, so a title
/// like "Debaixo…" stays a regular cifra.
public enum CifraVersionKind: Equatable, Sendable {
    case cifra
    case simplified
    case bass
    case drums
    case other

    public init(sourceURL: URL) {
        let parts = sourceURL.pathComponents.filter { $0 != "/" }
        // `/{artist}/{song}/` is the principal guitar chart.
        guard parts.count >= 3, let last = parts.last else {
            self = .cifra
            return
        }
        let token = last
            .lowercased()
            .replacingOccurrences(of: ".html", with: "")
        switch token {
        case "simplificada":
            self = .simplified
        case "baixo", "tabs-baixo", "bass":
            self = .bass
        case "bateria", "tabs-bateria", "drums":
            self = .drums
        default:
            self = .other
        }
    }

    public var displayName: String {
        switch self {
        case .cifra: return "Cifra"
        case .simplified: return "Simplificada"
        case .bass: return "Baixo"
        case .drums: return "Bateria"
        case .other: return "Outra versão"
        }
    }
}
