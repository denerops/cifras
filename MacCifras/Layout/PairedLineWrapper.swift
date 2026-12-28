import Foundation

/// CifraClub-style paired wrapping: a chord-only line and the lyric line
/// under it are sliced at the same columns and the chunks interleave
/// (chord chunk, lyric chunk, ...), so wrapped pairs stay aligned instead
/// of mixing into one flow or scrolling off-screen at large font sizes.
enum PairedLineWrapper {
    static func wrap(
        lines: [[CifraToken]],
        maxColumns: Int,
        transposeSemitones: Int
    ) -> [[CifraToken]] {
        guard maxColumns > 0 else { return lines }
        var result: [[CifraToken]] = []
        var index = 0
        while index < lines.count {
            let line = lines[index]
            if TabLineClassifier.isBlankLine(line)
                || TabLineClassifier.isTabLine(line)
                || TabLineClassifier.isTabDecorationLine(line)
                || TabLineClassifier.isStringStaffLine(line) {
                result.append(line)
                index += 1
                continue
            }
            if isChordGroupLine(line) {
                var chordLines: [[CifraToken]] = [line]
                var next = index + 1
                while next < lines.count, isChordGroupLine(lines[next]) {
                    chordLines.append(lines[next])
                    next += 1
                }
                // A chord header pinned to a tab block stays atomic with it.
                if next < lines.count, TabLineClassifier.isTabLine(lines[next]) {
                    result.append(contentsOf: chordLines)
                    index = next
                    continue
                }
                let lyricLine = (next < lines.count && isPureLyric(lines[next])) ? lines[next] : nil
                result.append(contentsOf: wrapGroup(
                    chordLines: chordLines,
                    lyricLine: lyricLine,
                    maxColumns: maxColumns,
                    transposeSemitones: transposeSemitones
                ))
                index = next + (lyricLine != nil ? 1 : 0)
                continue
            }
            if isPureLyric(line) {
                result.append(contentsOf: wrapLyricOnly(line, maxColumns: maxColumns))
                index += 1
                continue
            }
            result.append(contentsOf: wrapMixed(
                line,
                maxColumns: maxColumns,
                transposeSemitones: transposeSemitones
            ))
            index += 1
        }
        return result
    }

    // MARK: - Classification

    private static func isChordGroupLine(_ line: [CifraToken]) -> Bool {
        TabLineClassifier.isChordOnlyLine(line)
            && !TabLineClassifier.isBlankLine(line)
            && !TabLineClassifier.isTabLine(line)
            && !TabLineClassifier.isTabDecorationLine(line)
            && !TabLineClassifier.isStringStaffLine(line)
    }

    private static func isPureLyric(_ line: [CifraToken]) -> Bool {
        guard !line.isEmpty else { return false }
        var hasWords = false
        for token in line {
            switch token.kind {
            case .text(let value):
                if !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    hasWords = true
                }
            default:
                return false
            }
        }
        return hasWords
    }

    private static func displayName(_ name: String, transposeSemitones: Int) -> String {
        let displayed = Transpose.chord(name, by: transposeSemitones)
        return GlobalReaderSettings.simplifyChords ? Transpose.simplified(displayed) : displayed
    }

    // MARK: - Paired group

    private struct ChordPos {
        var token: CifraToken
        var col: Int
        var len: Int
    }

    private static func chordPositions(
        _ line: [CifraToken],
        transposeSemitones: Int
    ) -> [ChordPos] {
        var result: [ChordPos] = []
        var col = 0
        for token in line {
            switch token.kind {
            case .chord(let name), .tablatureChord(let name):
                let len = displayName(name, transposeSemitones: transposeSemitones).count
                result.append(ChordPos(token: token, col: col, len: len))
                col += len
            case .text(let value), .tablatureText(let value):
                col += value.count
            case .lineBreak:
                break
            }
        }
        return result
    }

    private static func wrapGroup(
        chordLines: [[CifraToken]],
        lyricLine: [CifraToken]?,
        maxColumns: Int,
        transposeSemitones: Int
    ) -> [[CifraToken]] {
        let lyric = Array(lyricLine.map { TabLineClassifier.lineText($0) } ?? "")
        let chordSets = chordLines.map { chordPositions($0, transposeSemitones: transposeSemitones) }
        var result: [[CifraToken]] = []
        var offset = 0
        var first = true
        while true {
            if !first {
                while offset < lyric.count, lyric[offset] == " " {
                    offset += 1
                }
            }
            first = false
            let hasLyric = offset < lyric.count
            let hasChords = chordSets.contains { set in
                set.contains { $0.col + $0.len > offset }
            }
            if !hasLyric && !hasChords { break }

            let end: Int
            if hasLyric {
                let limit = offset + maxColumns
                var candidate: Int
                if lyric.count <= limit {
                    candidate = lyric.count
                } else if let space = lastSpace(in: lyric, from: offset, before: limit) {
                    candidate = space
                } else {
                    candidate = limit
                }
                // A chord crossing the width limit moves whole to the next
                // chunk; pull the lyric break back to the last space before
                // it so the word under the chord stays with the chord.
                for set in chordSets {
                    if let crossing = set.first(where: {
                        $0.col > offset && $0.col < limit && $0.col + $0.len > limit
                    }) {
                        let space = lastSpace(in: lyric, from: offset, before: crossing.col)
                        candidate = min(candidate, space ?? crossing.col)
                        break
                    }
                }
                end = candidate > offset ? candidate : offset + maxColumns
            } else {
                let limit = offset + maxColumns
                var tailEnd = offset
                for set in chordSets {
                    for chord in set where chord.col < limit {
                        tailEnd = max(tailEnd, chord.col + chord.len)
                    }
                }
                end = tailEnd > offset ? tailEnd : limit
            }

            for set in chordSets {
                let inChunk = set.filter { $0.col >= offset && $0.col < end }
                if inChunk.isEmpty { continue }
                var tokens: [CifraToken] = []
                var cursor = offset
                for chord in inChunk {
                    if chord.col > cursor {
                        tokens.append(CifraToken(kind: .text(String(repeating: " ", count: chord.col - cursor))))
                    }
                    tokens.append(chord.token)
                    cursor = chord.col + chord.len
                }
                result.append(tokens)
            }
            if hasLyric, end > offset {
                let lyricEnd = min(end, lyric.count)
                result.append([CifraToken(kind: .text(String(lyric[offset..<lyricEnd])))])
            }
            if end <= offset { break }
            offset = end
        }
        return result
    }

    // MARK: - Single lines

    private static func wrapLyricOnly(_ line: [CifraToken], maxColumns: Int) -> [[CifraToken]] {
        let lyric = Array(TabLineClassifier.lineText(line))
        var result: [[CifraToken]] = []
        var offset = 0
        var first = true
        while offset < lyric.count {
            if !first {
                while offset < lyric.count, lyric[offset] == " " {
                    offset += 1
                }
            }
            first = false
            guard offset < lyric.count else { break }
            let limit = offset + maxColumns
            let end: Int
            if lyric.count <= limit {
                end = lyric.count
            } else if let space = lastSpace(in: lyric, from: offset, before: limit) {
                end = space
            } else {
                end = limit
            }
            if end > offset {
                result.append([CifraToken(kind: .text(String(lyric[offset..<end])))])
            }
            offset = max(end, offset + 1)
        }
        return result.isEmpty ? [line] : result
    }

    private static func wrapMixed(
        _ line: [CifraToken],
        maxColumns: Int,
        transposeSemitones: Int
    ) -> [[CifraToken]] {
        func tokenWidth(_ token: CifraToken) -> Int {
            switch token.kind {
            case .text(let value), .tablatureText(let value):
                return value.count
            case .chord(let name), .tablatureChord(let name):
                return displayName(name, transposeSemitones: transposeSemitones).count
            case .lineBreak:
                return 0
            }
        }

        var result: [[CifraToken]] = []
        var current: [CifraToken] = []
        var width = 0
        func seal() {
            if !current.isEmpty {
                result.append(current)
                current = []
                width = 0
            }
        }
        func appendText(_ value: String, makeToken: (String) -> CifraToken) {
            var rest = Array(value)
            while !rest.isEmpty {
                if width >= maxColumns {
                    seal()
                }
                let take = min(maxColumns - width, rest.count)
                current.append(makeToken(String(rest[..<take])))
                width += take
                rest = Array(rest[take...])
                if !rest.isEmpty {
                    seal()
                }
            }
        }

        for token in line {
            switch token.kind {
            case .text(let value):
                appendText(value) { CifraToken(kind: .text($0)) }
            case .tablatureText(let value):
                appendText(value) { CifraToken(kind: .tablatureText($0)) }
            case .chord, .tablatureChord:
                let tokenWidth = tokenWidth(token)
                if width > 0, width + tokenWidth > maxColumns {
                    seal()
                }
                current.append(token)
                width += tokenWidth
            case .lineBreak:
                continue
            }
        }
        seal()
        return result.isEmpty ? [line] : result
    }

    private static func lastSpace(in lyric: [Character], from offset: Int, before limit: Int) -> Int? {
        guard limit > offset else { return nil }
        let upper = min(limit, lyric.count)
        var index = upper - 1
        while index > offset {
            if lyric[index] == " " {
                return index
            }
            index -= 1
        }
        return nil
    }
}
