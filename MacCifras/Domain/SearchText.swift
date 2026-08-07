import Foundation

public enum SearchText {
    /// Lowercase + strip diacritics for accent-insensitive search ("legiao" → "legiao").
    public static func fold(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            .lowercased()
    }

    /// Folded A–Z initial for alphabet tags (`Água` → `A`). Non-letter names return `nil`.
    public static func initialLetter(for value: String) -> Character? {
        let folded = fold(value)
        guard let first = folded.first else { return nil }
        guard first.isLetter, first.isASCII else { return nil }
        return Character(first.uppercased())
    }

    public static func isPlausibleArtistName(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 120 else { return false }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") { return false }
        if lower.contains(".js") || lower.contains(".css") { return false }
        if trimmed.contains("://") { return false }
        if looksLikeReactServerRef(trimmed) { return false }
        return true
    }

    public static func isPlausibleSongTitle(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 160 else { return false }
        if looksLikeReactServerRef(trimmed) { return false }
        return true
    }

    /// Next.js flight refs / leaked RSC payloads mistaken for metadata.
    public static func looksLikeReactServerRef(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("$") { return true }
        let lower = trimmed.lowercased()
        if lower.contains("props:") { return true }
        if lower.contains("songdata") { return true }
        if lower.contains("classname") { return true }
        if lower.contains("gridcontainer") { return true }
        if lower.contains("\"song\"") || lower.contains("\\\"song\\\"") { return true }
        return false
    }
}
