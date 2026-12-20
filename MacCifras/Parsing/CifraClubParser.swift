import Foundation

public enum CifraClubParserError: LocalizedError, Sendable {
    case missingCifraBody
    case missingMetadata

    public var errorDescription: String? {
        switch self {
        case .missingCifraBody:
            return "Não encontrei a cifra nesta página."
        case .missingMetadata:
            return "Não consegui ler os metadados da música."
        }
    }
}

public struct CifraClubParser: Sendable {
    public init() {}

    public func parse(html: String, sourceURL: URL) throws -> SongDocument {
        guard let preInner = extractPreInnerHTML(from: html) else {
            throw CifraClubParserError.missingCifraBody
        }

        let meta = songMetadataBlock(from: html)
        let titleParts = titleTag(from: html)?.components(separatedBy: " - ")
        let rscSongArtist = rscSongAndArtist(in: html)
        let title = [
            jsString(in: meta ?? html, key: "name"),
            rscSongArtist?.song,
            titleParts?.first,
            rscMetadataString(in: html, key: "song"),
        ]
        .compactMap { decodeText($0) }
        .first(where: SearchText.isPlausibleSongTitle)
            ?? "Sem título"
        let artist = [
            jsString(in: meta ?? html, key: "artist"),
            rscSongArtist?.artist,
            titleParts?.dropFirst().first,
            rscMetadataString(in: html, key: "artist"),
        ]
        .compactMap { decodeText($0) }
        .first(where: SearchText.isPlausibleArtistName)
            ?? "Artista desconhecido"
        let key = SongKey.normalized(
            decodeText(jsString(in: meta ?? html, key: "key")) ?? ""
        )
        let tuning = decodeText(
            jsString(in: meta ?? html, key: "tuning")
                ?? attributeValue(in: html, name: "data-tuning")
        ) ?? ""
        let capo = jsInt(in: meta ?? html, key: "capo") ?? capoCasa(in: html) ?? 0
        // Legacy pages use `songId`; Next.js `songData` uses `id` beside `chords`.
        let songId = (jsInt(in: meta ?? html, key: "songId") ?? songDataID(in: meta ?? html))
            .map(String.init) ?? sourceURL.absoluteString

        let tokens = tokenizeCifra(preInner)
        let chords = parseChords(from: html, bodyChordNames: chordNames(in: tokens))

        return SongDocument(
            id: songId,
            title: title,
            artist: artist,
            key: key,
            capo: capo,
            tuning: tuning,
            sourceURL: sourceURL,
            tokens: tokens,
            chords: chords
        )
    }

    /// Artist slug from a song URL (`/oasis/wonderwall/` → `oasis`).
    public static func artistSlug(from url: URL) -> String? {
        let parts = url.path.split(separator: "/").map(String.init)
        guard let slug = parts.first, !slug.isEmpty, !slug.contains(".") else { return nil }
        return slug
    }

    /// Full song-list page for an artist slug.
    public static func artistSongsListURL(slug: String) -> URL {
        URL(string: "https://www.cifraclub.com.br/\(slug)/musicas.html")!
    }

    /// Artist profile (`/{slug}/`) — shows weekly \"Mais exibidas\" ranking.
    public static func artistPageURL(slug: String) -> URL {
        URL(string: "https://www.cifraclub.com.br/\(slug)/")!
    }

    /// Numeric artist id used by the explore pages (`/explorar/musicas/?artist=1417`).
    /// `/{slug}/musicas.html` carries it in its transcription-filter tabs.
    public static func artistNumericID(in html: String) -> Int? {
        guard let regex = try? NSRegularExpression(
            pattern: #"/explorar/musicas/\?artist=(\d+)"#
        ) else { return nil }
        let ns = html as NSString
        guard let match = regex.firstMatch(
            in: html, range: NSRange(location: 0, length: ns.length)
        ), match.numberOfRanges > 1 else { return nil }
        return Int(ns.substring(with: match.range(at: 1)))
    }

    /// One page (50 songs) of an artist's full catalog.
    /// `/{slug}/musicas.html` is page 1; later pages live here.
    public static func artistExploreURL(artistID: Int, page: Int) -> URL {
        URL(string: "https://www.cifraclub.com.br/explorar/musicas/?artist=\(artistID)&page=\(max(1, page))")!
    }

    /// Parses the weekly hits block on `/{slug}/` (\"Mais exibidas\" on Cifra Club).
    public func parseArtistFeaturedSongs(
        html: String,
        artistSlug: String,
        baseURL: URL
    ) -> [ArtistFeaturedSong] {
        guard let block = featuredSongsPayload(in: html) else { return [] }

        let ns = block as NSString
        let full = NSRange(location: 0, length: ns.length)
        let pattern =
            #"\\"name\\":\\"([^\\]+)\\",\\"slug\\":\\"([^\\]+)\\".*?\\"hits\\":(\d+)"#

        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else {
            return []
        }

        let hostBase = baseURL.scheme.flatMap { scheme in
            baseURL.host.map { "\(scheme)://\($0)" }
        } ?? "https://www.cifraclub.com.br"

        var result: [ArtistFeaturedSong] = []
        regex.enumerateMatches(in: block, options: [], range: full) { match, _, _ in
            guard let match, match.numberOfRanges > 3 else { return }
            let title = TextUnescape.javaScriptString(ns.substring(with: match.range(at: 1)))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let slug = ns.substring(with: match.range(at: 2))
            let hits = Int(ns.substring(with: match.range(at: 3))) ?? 0
            guard !title.isEmpty, !slug.isEmpty else { return }
            let path = "/\(artistSlug)/\(slug)/"
            guard let url = URL(string: hostBase + path) else { return }
            result.append(ArtistFeaturedSong(title: title, sourceURL: url, hitsWeek: hits))
        }
        return result
    }

    private func featuredSongsPayload(in html: String) -> String? {
        guard let start = html.range(of: "\\\"songs\\\":[{") else { return nil }
        let tail = html[start.lowerBound...]
        let endMarkers = [
            "],\\\"externalURLs\\\"",
            "],\\\"instrument\\\":\\\"$undefined\\\"}],",
        ]
        for marker in endMarkers {
            if let end = tail.range(of: marker) {
                return String(tail[..<end.lowerBound])
            }
        }
        // Featured block is short; cap scan window if the page layout changes again.
        return String(tail.prefix(120_000))
    }

    /// Parses `/{slug}/musicas.html` into ordered title + URL entries.
    public func parseArtistSongList(
        html: String,
        artistSlug: String,
        baseURL: URL
    ) -> [ArtistCatalogEntry] {
        var titlesByPath: [String: String] = [:]

        func remember(title: String, path: String) {
            let normalizedPath = path.hasSuffix("/") ? path : path + "/"
            let trimmed = TextUnescape.javaScriptString(title)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            if titlesByPath[normalizedPath] == nil {
                titlesByPath[normalizedPath] = trimmed
            }
        }

        let ns = html as NSString
        let full = NSRange(location: 0, length: ns.length)

        // Escaped RSC payload: \"primaryLabel\":\"Wonderwall\" … \"href\":\"/oasis/wonderwall/\"
        let escapedLabelPattern =
            #"\\"primaryLabel\\"\s*:\s*\\"([^"\\]*)\\"[\s\S]{0,160}?\\"href\\"\s*:\s*\\"(/\#(artistSlug)/[a-zA-Z0-9_-]+/?)\\""#
        if let regex = try? NSRegularExpression(pattern: escapedLabelPattern, options: []) {
            regex.enumerateMatches(in: html, options: [], range: full) { match, _, _ in
                guard let match, match.numberOfRanges > 2 else { return }
                remember(
                    title: ns.substring(with: match.range(at: 1)),
                    path: ns.substring(with: match.range(at: 2))
                )
            }
        }

        // Plain JSON: "primaryLabel":"Wonderwall" … "href":"/oasis/wonderwall/"
        let plainLabelPattern =
            #""primaryLabel"\s*:\s*"([^"]+)"[\s\S]{0,160}?"href"\s*:\s*"(/\#(artistSlug)/[a-zA-Z0-9_-]+/?)"#
        if let regex = try? NSRegularExpression(pattern: plainLabelPattern, options: []) {
            regex.enumerateMatches(in: html, options: [], range: full) { match, _, _ in
                guard let match, match.numberOfRanges > 2 else { return }
                remember(
                    title: ns.substring(with: match.range(at: 1)),
                    path: ns.substring(with: match.range(at: 2))
                )
            }
        }

        var orderedPaths: [String] = []
        var seen = Set<String>()
        let hrefPattern = #"href=["'](/\#(artistSlug)/([a-zA-Z0-9_-]+)/?)["']"#
        if let regex = try? NSRegularExpression(pattern: hrefPattern, options: [.caseInsensitive]) {
            regex.enumerateMatches(in: html, options: [], range: full) { match, _, _ in
                guard let match, match.numberOfRanges > 2 else { return }
                let path = ns.substring(with: match.range(at: 1))
                let songSlug = ns.substring(with: match.range(at: 2))
                guard songSlug.lowercased() != "musicas" else { return }
                let normalizedPath = path.hasSuffix("/") ? path : path + "/"
                guard !seen.contains(normalizedPath) else { return }
                seen.insert(normalizedPath)
                orderedPaths.append(normalizedPath)
                if titlesByPath[normalizedPath] == nil {
                    titlesByPath[normalizedPath] = Self.displayTitle(fromSongSlug: songSlug)
                }
            }
        }

        // If the page only embeds RSC JSON (no <a href>), fall back to JSON order.
        if orderedPaths.isEmpty {
            orderedPaths = titlesByPath.keys.sorted()
        }

        let hostBase = baseURL.scheme.flatMap { scheme in
            baseURL.host.map { "\(scheme)://\($0)" }
        } ?? "https://www.cifraclub.com.br"

        return orderedPaths.enumerated().compactMap { index, path in
            guard let title = titlesByPath[path],
                  let url = URL(string: hostBase + path)
            else { return nil }
            return ArtistCatalogEntry(title: title, sourceURL: url, sortIndex: index)
        }
    }

    public static func displayTitle(fromSongSlug slug: String) -> String {
        slug
            .replacingOccurrences(of: "-", with: " ")
            .split(separator: " ")
            .map { part -> String in
                let word = String(part)
                guard let first = word.first else { return word }
                return String(first).uppercased() + word.dropFirst()
            }
            .joined(separator: " ")
    }

    /// Artist photo from the song-page sidebar (`#side-menu` → artist link).
    public func artistImageURL(in html: String) -> URL? {
        // `<div ... id="side-menu"><a href="/oasis/"><img src="https://akamai.sscdn.co/letras/...">`
        let patterns = [
            #"id=["']side-menu["'][^>]*>\s*<a[^>]+href=["'][^"']+["'][^>]*>\s*<img[^>]+src=["'](https://[^"']+)["']"#,
            #"id=["']side-menu["'][\s\S]{0,400}?src=["'](https://akamai\.sscdn\.co/letras/[^"']+)["']"#,
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
                continue
            }
            let ns = html as NSString
            guard let match = regex.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)),
                  match.numberOfRanges > 1
            else { continue }
            let raw = ns.substring(with: match.range(at: 1))
            if let url = URL(string: raw), url.host?.contains("sscdn") == true {
                return url
            }
        }
        return nil
    }

    /// Musical style from the artist profile page header: a `?genre=<id>` link
    /// labelled “Estilo musical” (e.g. `genre=5">MPB</a>`).
    public func artistGenre(in html: String) -> String? {
        let patterns = [
            #"genre=\d+"[^>]*>([^<]+)</a>\s*<p[^>]*>\s*Estilo musical\s*</p>"#,
            #"genre=\d+"[^>]*>([^<]+)</a>"#,
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
                continue
            }
            let ns = html as NSString
            guard let match = regex.firstMatch(
                in: html, range: NSRange(location: 0, length: ns.length)
            ), match.numberOfRanges > 1 else { continue }
            let genre = TextUnescape.javaScriptString(ns.substring(with: match.range(at: 1)))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !genre.isEmpty { return genre }
        }
        return nil
    }

    /// Artist photo from the artist profile page (`/{slug}/`), whose `og:image`
    /// is the artist photo. Song pages cannot reuse this: their `og:image` is
    /// the album cover, not the artist.
    public func artistProfileImageURL(in html: String) -> URL? {
        let patterns = [
            #"property=["']og:image["'][^>]*?content=["'](https://[^"']+)["']"#,
            #"content=["'](https://[^"']+)["'][^>]*?property=["']og:image["']"#,
            #"\\"og:image\\",\\"content\\":\\"(https://[^\\"]+)\\""#,
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
                continue
            }
            let ns = html as NSString
            guard let match = regex.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)),
                  match.numberOfRanges > 1
            else { continue }
            let raw = ns.substring(with: match.range(at: 1))
            if let url = URL(string: raw),
               url.host?.contains("sscdn") == true,
               url.path.contains("fotos") {
                return url
            }
        }
        return nil
    }

    // MARK: - HTML extraction

    private func extractPreInnerHTML(from html: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"<pre[^>]*>([\s\S]*?)</pre>"#, options: []) else {
            return nil
        }
        let ns = html as NSString
        guard let match = regex.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1
        else {
            return nil
        }
        return ns.substring(with: match.range(at: 1))
    }

    private func titleTag(from html: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"<title>([^<]+)</title>"#, options: .caseInsensitive) else {
            return nil
        }
        let ns = html as NSString
        guard let m = regex.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1
        else { return nil }
        return ns.substring(with: m.range(at: 1))
    }

    /// Prefer the song config object that contains `contentSelector` / `chords` / `songData`.
    private func songMetadataBlock(from html: String) -> String? {
        let anchors = ["contentSelector:", "chords:", "\\\"chords\\\":", "\"chords\":", "songData"]
        guard let anchor = anchors.lazy.compactMap({ html.range(of: $0) }).first else { return nil }
        let start = html.index(anchor.lowerBound, offsetBy: -1200, limitedBy: html.startIndex) ?? html.startIndex
        let end = html.index(anchor.upperBound, offsetBy: 800, limitedBy: html.endIndex) ?? html.endIndex
        return String(html[start..<end])
    }

    /// Legacy inline JS: `name: 'Wonderwall'`.
    private func jsString(in html: String, key: String) -> String? {
        let pattern = #"\#(key):\s*'((?:\\.|[^'])*)'"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = html as NSString
        guard let m = regex.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1
        else { return nil }
        return TextUnescape.javaScriptString(ns.substring(with: m.range(at: 1)))
    }

    private func jsInt(in html: String, key: String) -> Int? {
        let pattern = #"\#(key):\s*(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = html as NSString
        guard let m = regex.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1
        else { return nil }
        return Int(ns.substring(with: m.range(at: 1)))
    }

    /// Prefers the concrete pair `\"song\":\"Corcovado\",\"artist\":\"Tom Jobim\"` over RSC refs.
    private func rscSongAndArtist(in html: String) -> (song: String, artist: String)? {
        let patterns = [
            #""song"\s*:\s*"([^"\\]+)"\s*,\s*"artist"\s*:\s*"([^"\\]+)""#,
            #"\\"song\\"\s*:\s*\\"([^"\\]+)\\"\s*,\s*\\"artist\\"\s*:\s*\\"([^"\\]+)\\""#,
        ]
        let ns = html as NSString
        let full = NSRange(location: 0, length: ns.length)
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let matches = regex.matches(in: html, options: [], range: full)
            for match in matches where match.numberOfRanges > 2 {
                let song = TextUnescape.javaScriptString(ns.substring(with: match.range(at: 1)))
                let artist = TextUnescape.javaScriptString(ns.substring(with: match.range(at: 2)))
                if SearchText.isPlausibleSongTitle(song), SearchText.isPlausibleArtistName(artist) {
                    return (song, artist)
                }
            }
        }
        return nil
    }

    /// Single RSC string field. Skips React refs like `$5:props:…:songData`.
    private func rscMetadataString(in html: String, key: String) -> String? {
        // Do not use `(?:\\.|…)` here: `\"` is the value terminator in escaped RSC payloads,
        // and treating it as an escape consumes the rest of the flight data as the "title".
        let patterns = [
            #""\#(key)"\s*:\s*"([^"\\]+)""#,
            #"\\"\#(key)\\"\s*:\s*\\"([^"\\]+)\\""#,
        ]
        let ns = html as NSString
        let full = NSRange(location: 0, length: ns.length)
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let matches = regex.matches(in: html, options: [], range: full)
            for match in matches where match.numberOfRanges > 1 {
                let value = TextUnescape.javaScriptString(ns.substring(with: match.range(at: 1)))
                if key == "song", SearchText.isPlausibleSongTitle(value) { return value }
                if key == "artist", SearchText.isPlausibleArtistName(value) { return value }
                if key != "song", key != "artist", !value.isEmpty { return value }
            }
        }
        return nil
    }

    private func attributeValue(in html: String, name: String) -> String? {
        let pattern = #"\#(name)\s*=\s*["']([^"']+)["']"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return nil
        }
        let ns = html as NSString
        guard let m = regex.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1
        else { return nil }
        return ns.substring(with: m.range(at: 1))
    }

    /// Visible label like `2ª casa` next to Capotraste.
    private func capoCasa(in html: String) -> Int? {
        let pattern = #"(\d+)\s*ª\s*casa"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return nil
        }
        let ns = html as NSString
        guard let m = regex.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1
        else { return nil }
        return Int(ns.substring(with: m.range(at: 1)))
    }

    /// `songData` id that appears just before the chords array (`"id":1441` … `"chords":`).
    private func songDataID(in html: String) -> Int? {
        let patterns = [
            #""id"\s*:\s*(\d+)[\s\S]{0,400}"chords"\s*:"#,
            #"\\"id\\"\s*:\s*(\d+)[\s\S]{0,400}\\"chords\\"\s*:"#,
        ]
        let ns = html as NSString
        let full = NSRange(location: 0, length: ns.length)
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let m = regex.firstMatch(in: html, range: full),
                  m.numberOfRanges > 1
            else { continue }
            return Int(ns.substring(with: m.range(at: 1)))
        }
        return nil
    }

    private func decodeText(_ value: String?) -> String? {
        guard let value else { return nil }
        let decoded = TextUnescape.displayString(value)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return decoded.isEmpty ? nil : decoded
    }

    // MARK: - Tokens

    public func tokenizeCifra(_ innerHTML: String) -> [CifraToken] {
        var tokens: [CifraToken] = []
        let normalized = innerHTML
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)

        var cursor = normalized.startIndex
        while cursor < normalized.endIndex {
            if let tabRange = tablaturaRange(in: normalized, from: cursor) {
                if cursor < tabRange.lowerBound {
                    appendSegment(String(normalized[cursor..<tabRange.lowerBound]), into: &tokens, isTablature: false)
                }
                let inner = tablaturaInnerHTML(String(normalized[tabRange]))
                appendSegment(inner, into: &tokens, isTablature: true)
                cursor = tabRange.upperBound
            } else {
                appendSegment(String(normalized[cursor...]), into: &tokens, isTablature: false)
                break
            }
        }

        return tokens
    }

    /// Locates a `<span class="tablatura">` / `<span class="tab">` including nested spans.
    private func tablaturaRange(in html: String, from start: String.Index) -> Range<String.Index>? {
        let slice = html[start...]
        guard let open = slice.range(
            of: #"<span[^>]*\bclass\s*=\s*["'](?:tablatura|tab)["'][^>]*>"#,
            options: [.regularExpression, .caseInsensitive]
        ) else {
            return nil
        }

        var depth = 0
        var i = open.lowerBound
        while i < html.endIndex {
            let rest = html[i...]
            if let openTag = rest.range(
                of: #"^<span\b[^>]*>"#,
                options: [.regularExpression, .caseInsensitive]
            ) {
                depth += 1
                i = openTag.upperBound
                continue
            }
            if let closeTag = rest.range(
                of: #"^</span\s*>"#,
                options: [.regularExpression, .caseInsensitive]
            ) {
                depth -= 1
                i = closeTag.upperBound
                if depth == 0 {
                    return open.lowerBound..<i
                }
                continue
            }
            i = html.index(after: i)
        }
        return nil
    }

    private func tablaturaInnerHTML(_ outer: String) -> String {
        guard let openEnd = outer.range(of: ">", options: []) else { return outer }
        // Drop opening tag; closing </span> already excluded by range end when depth hits 0,
        // but outer still includes the final close — strip last closing tag.
        var inner = String(outer[openEnd.upperBound...])
        if let close = inner.range(
            of: #"</span\s*>\s*$"#,
            options: [.regularExpression, .caseInsensitive]
        ) {
            inner.removeSubrange(close)
        }
        return inner
    }

    private func appendSegment(_ html: String, into tokens: inout [CifraToken], isTablature: Bool) {
        // Site now emits `<b data-chord-name="Em7" …>Em7</b>`; legacy was bare `<b>Em7</b>`.
        let pattern = #"<b\b([^>]*)>(.*?)</b>"#
        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: [.dotMatchesLineSeparators, .caseInsensitive]
        ) else {
            appendText(html, into: &tokens, isTablature: isTablature)
            return
        }

        let ns = html as NSString
        let full = NSRange(location: 0, length: ns.length)
        var cursor = 0

        regex.enumerateMatches(in: html, options: [], range: full) { match, _, _ in
            guard let match, match.numberOfRanges > 2 else { return }
            let attrsRange = match.range(at: 1)
            let chordRange = match.range(at: 2)
            let fullRange = match.range(at: 0)

            if fullRange.location > cursor {
                let plain = ns.substring(with: NSRange(location: cursor, length: fullRange.location - cursor))
                appendText(plain, into: &tokens, isTablature: isTablature)
            }

            let attrs = ns.substring(with: attrsRange)
            let fromAttr = attributeValue(in: attrs, name: "data-chord-name")
            let chordName = (fromAttr?.trimmingCharacters(in: .whitespacesAndNewlines))
                .flatMap { $0.isEmpty ? nil : $0 }
                ?? stripTags(ns.substring(with: chordRange))
            if !chordName.isEmpty {
                tokens.append(
                    .init(kind: isTablature ? .tablatureChord(chordName) : .chord(chordName))
                )
            }
            cursor = fullRange.location + fullRange.length
        }

        if cursor < ns.length {
            appendText(ns.substring(from: cursor), into: &tokens, isTablature: isTablature)
        }
    }

    private func appendText(_ raw: String, into tokens: inout [CifraToken], isTablature: Bool) {
        // Preserve newlines — do not trim. Metadata decoding trims; cifra body must not.
        let text = TextUnescape.displayString(stripTags(raw))
        guard !text.isEmpty else { return }

        var buffer = ""
        for ch in text {
            if ch == "\n" {
                if !buffer.isEmpty {
                    tokens.append(
                        .init(kind: isTablature ? .tablatureText(buffer) : .text(buffer))
                    )
                    buffer = ""
                }
                tokens.append(.init(kind: .lineBreak))
            } else {
                buffer.append(ch)
            }
        }
        if !buffer.isEmpty {
            tokens.append(
                .init(kind: isTablature ? .tablatureText(buffer) : .text(buffer))
            )
        }
    }

    private func chordNames(in tokens: [CifraToken]) -> [String] {
        var seen = Set<String>()
        var names: [String] = []
        for token in tokens {
            let name: String?
            switch token.kind {
            case .chord(let value), .tablatureChord(let value):
                name = value
            default:
                name = nil
            }
            if let name, !seen.contains(name) {
                seen.insert(name)
                names.append(name)
            }
        }
        return names
    }

    private func stripTags(_ value: String) -> String {
        value.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
    }

    // MARK: - Chords JSON

    private func parseChords(from html: String, bodyChordNames: [String]) -> [Chord] {
        guard let json = extractChordsJSON(from: html),
              let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([RawChord].self, from: data)
        else {
            return bodyChordNames.map { Chord(displayName: $0, shapeName: $0, shapes: []) }
        }

        var byAlt: [String: RawChord] = [:]
        var byName: [String: RawChord] = [:]
        for item in decoded {
            byName[item.name] = item
            if let alt = item.altName {
                byAlt[alt] = item
            }
        }

        var result: [Chord] = []
        var used = Set<String>()

        for bodyName in bodyChordNames {
            let raw = byAlt[bodyName] ?? byName[bodyName]
            let shapes = raw.map(shapesFromRaw) ?? []
            let shapeName = raw?.name ?? bodyName
            result.append(Chord(displayName: bodyName, shapeName: shapeName, shapes: shapes))
            used.insert(bodyName)
        }

        for item in decoded where !used.contains(item.altName ?? item.name) && !used.contains(item.name) {
            let display = item.altName ?? item.name
            result.append(Chord(displayName: display, shapeName: item.name, shapes: shapesFromRaw(item)))
        }

        return result
    }

    private func shapesFromRaw(_ raw: RawChord) -> [ChordShape] {
        var shapes: [ChordShape] = []
        for entry in raw.shapeList ?? [] {
            for tuningEntry in entry.shapeTunings ?? [] {
                for shape in tuningEntry.shapes ?? [] {
                    let frets = shape.split(separator: " ").map(String.init)
                    if frets.isEmpty { continue }
                    shapes.append(
                        ChordShape(
                            instrumentType: entry.instrumentType,
                            tuning: tuningEntry.tuning ?? "default",
                            frets: frets
                        )
                    )
                }
            }
        }
        return shapes
    }

    private func extractChordsJSON(from html: String) -> String? {
        // Legacy: `chords: [{...}]`
        // Next.js RSC: `"chords":[{...}]` or escaped `\"chords\":[{...}]`
        let markers = ["chords:", "\"chords\":", "\\\"chords\\\":"]
        for marker in markers {
            guard let startRange = html.range(of: marker) else { continue }
            let after = html[startRange.upperBound...]
            guard let bracket = after.firstIndex(of: "[") else { continue }
            if let raw = balancedJSONArray(from: after[bracket...]) {
                return unescapeJSONFragment(raw)
            }
        }
        return nil
    }

    private func balancedJSONArray(from start: Substring) -> String? {
        // Fret/shape strings never contain `[` / `]`, so a plain depth walk is enough
        // even when the RSC payload still has `\"` escapes.
        var depth = 0
        var i = start.startIndex
        while i < start.endIndex {
            let ch = start[i]
            if ch == "[" {
                depth += 1
            } else if ch == "]" {
                depth -= 1
                if depth == 0 {
                    return String(start[start.startIndex...i])
                }
            }
            i = start.index(after: i)
        }
        return nil
    }

    /// RSC embeds JSON with `\"` escapes; normalize before decoding.
    private func unescapeJSONFragment(_ raw: String) -> String {
        guard raw.contains("\\\"") else { return raw }
        return raw
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }
}

// MARK: - Raw JSON models

private struct RawChord: Decodable {
    let altName: String?
    let name: String
    let shapeList: [RawShapeEntry]?

    private enum CodingKeys: String, CodingKey {
        case altName, name, shapeList
        case chord, alt, shapes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        if container.contains(.name) {
            // Legacy: { "altName", "name", "shapeList":[{instrumentType, shapeTunings}] }
            name = try container.decode(String.self, forKey: .name)
            altName = try container.decodeIfPresent(String.self, forKey: .altName)
            shapeList = try container.decodeIfPresent([RawShapeEntry].self, forKey: .shapeList)
            return
        }

        // Current site: { "chord", "alt", "shapes": { "guitar": ["X 0 2 …"], … } }
        // Some songs also put non-array keys in `shapes` (e.g. `"fingers": "2 3 4"`).
        // A strict `[String: [String]]` decode then fails the whole chords array.
        name = try container.decode(String.self, forKey: .chord)
        altName = try container.decodeIfPresent(String.self, forKey: .alt)
        if let keyed = try container.decodeIfPresent(FlexibleShapeMap.self, forKey: .shapes) {
            shapeList = keyed.byInstrument.compactMap { instrument, frets -> RawShapeEntry? in
                guard let type = Self.instrumentType(for: instrument) else { return nil }
                return RawShapeEntry(
                    instrumentType: type,
                    shapeTunings: [RawShapeTuning(shapes: frets, tuning: "default")]
                )
            }
        } else {
            shapeList = nil
        }
    }

    private static func instrumentType(for key: String) -> Int? {
        switch key.lowercased() {
        case "guitar": return InstrumentKind.guitar.rawValue
        case "keyboard": return InstrumentKind.keyboard.rawValue
        case "ukulele": return InstrumentKind.ukulele.rawValue
        case "cavaco", "cavaquinho": return InstrumentKind.cavaquinho.rawValue
        default: return nil
        }
    }
}

/// Accepts `{ "guitar": ["X 0 2"], "fingers": "2 3 4" }` and keeps only fret arrays.
private struct FlexibleShapeMap: Decodable {
    let byInstrument: [String: [String]]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicCodingKey.self)
        var result: [String: [String]] = [:]
        for key in container.allKeys {
            if let frets = try? container.decode([String].self, forKey: key) {
                result[key.stringValue] = frets
            }
        }
        byInstrument = result
    }
}

private struct DynamicCodingKey: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

private struct RawShapeEntry: Decodable {
    let instrumentType: Int
    let shapeTunings: [RawShapeTuning]?

    init(instrumentType: Int, shapeTunings: [RawShapeTuning]?) {
        self.instrumentType = instrumentType
        self.shapeTunings = shapeTunings
    }
}

private struct RawShapeTuning: Decodable {
    let shapes: [String]?
    let tuning: String?

    init(shapes: [String]?, tuning: String?) {
        self.shapes = shapes
        self.tuning = tuning
    }
}
