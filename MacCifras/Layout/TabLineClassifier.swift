import Foundation

/// Classifies cifra lines for pagination and tablature rendering.
/// One module so packer and renderer share the same predicates.
public enum TabLineClassifier {
    public static func lineText(_ line: [CifraToken]) -> String {
        line.compactMap { token -> String? in
            switch token.kind {
            case .text(let value), .tablatureText(let value):
                return value
            default:
                return nil
            }
        }.joined()
    }

    public static func isBlankLine(_ line: [CifraToken]) -> Bool {
        guard !line.isEmpty else { return true }
        return line.allSatisfy { token in
            switch token.kind {
            case .text(let value), .tablatureText(let value):
                return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .lineBreak:
                return true
            case .chord, .tablatureChord:
                return false
            }
        }
    }

    public static func isTabLine(_ line: [CifraToken]) -> Bool {
        line.contains(where: \.isTablature) || looksLikeLegacyTabLine(line)
    }

    public static func looksLikeLegacyTabLine(_ line: [CifraToken]) -> Bool {
        looksLikeLegacyTabText(lineText(line))
    }

    public static func looksLikeLegacyTabText(_ raw: String) -> Bool {
        let text = raw.trimmingCharacters(in: .whitespaces)
        return text.range(of: #"^[EADGBCe]\|"#, options: .regularExpression) != nil
    }

    public static func isChordOnlyLine(_ line: [CifraToken]) -> Bool {
        guard !line.isEmpty else { return false }
        return line.allSatisfy { token in
            switch token.kind {
            case .chord, .tablatureChord:
                return true
            case .text(let value), .tablatureText(let value):
                return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .lineBreak:
                return true
            }
        }
    }

    public static func isTabDecorationLine(_ line: [CifraToken]) -> Bool {
        let text = lineText(line).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        return text.unicodeScalars.allSatisfy { scalar in
            scalar == "↓" || scalar == "↑" || CharacterSet.whitespaces.contains(scalar)
        }
    }

    /// Staff row inside a tablature card (continuous-string UI), stricter than `isTabLine`.
    public static func isStringStaffLine(_ line: [CifraToken]) -> Bool {
        let text = lineText(line).trimmingCharacters(in: .whitespaces)
        if looksLikeLegacyTabText(text) {
            return true
        }
        guard line.contains(where: \.isTablature) else { return false }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        return trimmed.contains("|") && (trimmed.contains("-") || trimmed.contains(where: \.isNumber))
    }

    public static func startsTabBlock(at index: Int, in lines: [[CifraToken]]) -> Bool {
        guard lines.indices.contains(index) else { return false }
        let line = lines[index]
        return isTabLine(line)
            || isTabDecorationLine(line)
            || (isChordOnlyLine(line)
                && index + 1 < lines.count
                && isTabLine(lines[index + 1]))
    }
}
