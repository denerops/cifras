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

    /// Plain triad form for beginners: drops extensions, added notes and slash bass.
    /// `A7(4)` → `A`, `C#m7` → `C#m`, `Eb7M` → `Eb`, `D11/F#` → `D`.
    public static func simplified(_ symbol: String) -> String {
        var main = symbol
        if let slash = main.firstIndex(of: "/") {
            main = String(main[..<slash])
        }
        while let open = main.firstIndex(of: "("),
              let close = main[open...].firstIndex(of: ")") {
            main.removeSubrange(open...close)
        }
        guard let (root, suffix) = splitRoot(main) else { return main }
        if suffix.hasPrefix("dim") { return root + "dim" }
        if suffix.hasPrefix("m"), !suffix.hasPrefix("maj") { return root + "m" }
        return root
    }

    /// Easy open-position keys preferred when suggesting capo fingerings.
    private static let easyMajorRoots: Set<String> = ["C", "G", "D", "A", "E", "F"]
    private static let easyMinorRoots: Set<String> = ["Am", "Em", "Dm", "Bm"]

    /// Suggests how to finger the current sounding key with a capo.
    /// Example: original A + transpose −2 → "Toque em G com capo 0" / best easy shape.
    public static func capoPlayHint(
        originalKey: String,
        songCapo: Int,
        transposeSemitones: Int
    ) -> String? {
        let trimmed = originalKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let sounding = key(trimmed, by: transposeSemitones)
        guard splitRoot(sounding) != nil else { return nil }
        let plainSounding = simplified(sounding)
        let minor = plainSounding.hasSuffix("m") && !plainSounding.hasSuffix("dim")

        var best: (capo: Int, fingering: String, score: Int)?
        for capo in 0...7 {
            let fingering = key(sounding, by: -capo)
            let plain = simplified(fingering)
            let score: Int
            if minor {
                score = easyMinorRoots.contains(plain) ? 0 : (plain.hasSuffix("m") ? 2 : 5)
            } else {
                let root = splitRoot(plain)?.root ?? plain
                score = easyMajorRoots.contains(root) ? 0 : 3
            }
            // Prefer the song's printed capo when scores tie.
            let preference = capo == max(0, songCapo) ? -1 : 0
            let ranked = score * 10 + capo + preference
            if best == nil || ranked < best!.score {
                best = (capo, plain, ranked)
            }
        }

        guard let best else { return nil }
        if best.capo == 0 {
            return "Toque em \(best.fingering)"
        }
        return "Toque em \(best.fingering) com capo \(best.capo)"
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
