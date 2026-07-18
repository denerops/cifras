import Foundation

public enum Transpose {
    private static let sharpNotes = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    private static let flatNotes = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]

    private static let enharmonic: [String: String] = [
        "Db": "C#", "Eb": "D#", "Gb": "F#", "Ab": "G#", "Bb": "A#",
        "Cb": "B", "Fb": "E", "E#": "F", "B#": "C",
    ]

    /// Transposes a chord symbol by `semitones` (−11...11 typical), preserving suffix.
    public static func chord(_ symbol: String, by semitones: Int) -> String {
        guard semitones != 0 else { return symbol }
        let steps = ((semitones % 12) + 12) % 12
        guard steps != 0 else { return symbol }

        if let slash = symbol.firstIndex(of: "/") {
            let bass = String(symbol[symbol.index(after: slash)...])
            let main = String(symbol[..<slash])
            return transposeSingle(main, steps: steps) + "/" + transposeSingle(bass, steps: steps)
        }
        return transposeSingle(symbol, steps: steps)
    }

    public static func key(_ key: String, by semitones: Int) -> String {
        chord(key, by: semitones)
    }

    private static func transposeSingle(_ symbol: String, steps: Int) -> String {
        guard let (root, suffix) = splitRoot(symbol) else { return symbol }
        let preferFlats = root.contains("b")
        let normalized = enharmonic[root] ?? root
        guard let index = sharpNotes.firstIndex(of: normalized) else { return symbol }

        let newIndex = (index + steps) % 12
        let newRoot = preferFlats ? flatNotes[newIndex] : sharpNotes[newIndex]
        return newRoot + suffix
    }

    private static func splitRoot(_ symbol: String) -> (root: String, suffix: String)? {
        let chars = Array(symbol)
        guard let first = chars.first, first.isLetter else { return nil }

        var root = String(first).uppercased()
        var i = 1
        if chars.count > 1 {
            let second = chars[1]
            if second == "#" || second == "b" {
                root.append(second)
                i = 2
            }
        }
        let suffix = String(chars[i...])
        return (root, suffix)
    }
}
