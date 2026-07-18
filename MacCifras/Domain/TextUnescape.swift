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

    public static func htmlEntities(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
    }

    public static func needsJavaScriptDecode(_ value: String) -> Bool {
        value.contains("\\u") || value.contains("\\'") || value.contains("\\\"")
    }
}
