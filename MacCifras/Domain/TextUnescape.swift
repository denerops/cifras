import Foundation

public enum TextUnescape {
    /// Decodes JS/JSON-style escapes such as `\u0027`, `\'`, `\\`, `\n`.
    public static func javaScriptString(_ value: String) -> String {
        var result = ""
        result.reserveCapacity(value.count)
        var index = value.startIndex

        while index < value.endIndex {
            let char = value[index]
            if char != "\\" {
                result.append(char)
                index = value.index(after: index)
                continue
            }

            let next = value.index(after: index)
            guard next < value.endIndex else {
                result.append(char)
                break
            }

            switch value[next] {
            case "u":
                let hexStart = value.index(after: next)
                if let hexEnd = value.index(hexStart, offsetBy: 4, limitedBy: value.endIndex),
                   hexEnd <= value.endIndex
                {
                    let hex = String(value[hexStart..<hexEnd])
                    if let scalarValue = UInt32(hex, radix: 16),
                       let scalar = UnicodeScalar(scalarValue)
                    {
                        result.append(Character(scalar))
                        index = hexEnd
                        continue
                    }
                }
                result.append(char)
                index = next
            case "n":
                result.append("\n")
                index = value.index(after: next)
            case "r":
                result.append("\r")
                index = value.index(after: next)
            case "t":
                result.append("\t")
                index = value.index(after: next)
            case "'", "\"", "\\", "/":
                result.append(value[next])
                index = value.index(after: next)
            default:
                result.append(value[next])
                index = value.index(after: next)
            }
        }

        return result
    }

    /// JS string escapes, then HTML entities (`&#x27;`, `&amp;`, …).
    public static func displayString(_ value: String) -> String {
        htmlEntities(javaScriptString(value))
    }

    public static func htmlEntities(_ value: String) -> String {
        guard value.contains("&") else { return value }

        var output = ""
        output.reserveCapacity(value.count)
        var index = value.startIndex

        while index < value.endIndex {
            if value[index] == "&",
               let semicolon = value[index...].firstIndex(of: ";"),
               semicolon > value.index(after: index),
               value.distance(from: index, to: semicolon) <= 12
            {
                let nameStart = value.index(after: index)
                if let decoded = decodeHTMLEntity(value[nameStart..<semicolon]) {
                    output.append(decoded)
                    index = value.index(after: semicolon)
                    continue
                }
            }
            output.append(value[index])
            index = value.index(after: index)
        }
        return output
    }

    public static func needsJavaScriptDecode(_ value: String) -> Bool {
        value.contains("\\u") || value.contains("\\'") || value.contains("\\\"")
    }

    private static func decodeHTMLEntity(_ entity: Substring) -> String? {
        if entity.first == "#" {
            let numeric = entity.dropFirst()
            let codePoint: UInt32?
            if numeric.first == "x" || numeric.first == "X" {
                codePoint = UInt32(String(numeric.dropFirst()), radix: 16)
            } else {
                codePoint = UInt32(String(numeric), radix: 10)
            }
            guard let codePoint, let scalar = UnicodeScalar(codePoint), scalar != "\0" else {
                return nil
            }
            return String(Character(scalar))
        }

        switch entity {
        case "amp": return "&"
        case "lt": return "<"
        case "gt": return ">"
        case "quot": return "\""
        case "apos", "rsquo", "lsquo": return "'"
        case "rdquo", "ldquo": return "\""
        case "nbsp": return "\u{00A0}"
        case "ndash": return "–"
        case "mdash": return "—"
        case "hellip": return "…"
        default: return nil
        }
    }
}
