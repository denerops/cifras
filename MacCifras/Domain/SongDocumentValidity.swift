import Foundation

extension SongDocument {
    /// Cached parse is untrustworthy and should be re-fetched.
    public var needsRefresh: Bool {
        hasBrokenLineBreaks
            || needsTablatureReparse
            || needsChordReparse
            || needsMetadataRefresh
            || needsShapeReparse
    }

    /// Title/artist captured from Next.js flight refs instead of real metadata.
    public var needsMetadataRefresh: Bool {
        SearchText.looksLikeReactServerRef(title)
            || SearchText.looksLikeReactServerRef(artist)
            || !SearchText.isPlausibleSongTitle(title)
    }

    /// Site markup changed so chords were stored as plain text (no `<b>` markers).
    public var needsChordReparse: Bool {
        let hasChordToken = tokens.contains { token in
            switch token.kind {
            case .chord, .tablatureChord:
                return true
            default:
                return false
            }
        }
        if hasChordToken { return false }

        let textChars = tokens.reduce(into: 0) { count, token in
            switch token.kind {
            case .text(let value), .tablatureText(let value):
                count += value.count
            default:
                break
            }
        }
        return textChars > 80
    }

    /// Older cached parses stripped newlines — few breaks with lots of text.
    public var hasBrokenLineBreaks: Bool {
        let breaks = tokens.reduce(into: 0) { count, token in
            if case .lineBreak = token.kind { count += 1 }
        }
        let textChars = tokens.reduce(into: 0) { count, token in
            switch token.kind {
            case .text(let value), .tablatureText(let value):
                count += value.count
            default:
                break
            }
        }
        return breaks < 3 && textChars > 80
    }

    /// Chord names exist in the body but diagrams were dropped (malformed shapes JSON).
    public var needsShapeReparse: Bool {
        let hasChordToken = tokens.contains { token in
            switch token.kind {
            case .chord, .tablatureChord:
                return true
            default:
                return false
            }
        }
        guard hasChordToken, !chords.isEmpty else { return false }
        return chords.allSatisfy(\.shapes.isEmpty)
    }

    /// Cached songs that still store tab as plain text need a re-fetch.
    public var needsTablatureReparse: Bool {
        let hasMarked = tokens.contains(where: \.isTablature)
        if hasMarked { return false }
        return tokens.contains { token in
            guard case .text(let value) = token.kind else { return false }
            return TabLineClassifier.looksLikeLegacyTabText(value)
        }
    }
}
