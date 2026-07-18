import AppKit
import Foundation
import MacCifrasCore
import Observation

enum LibraryRoute: Hashable {
    case artist(StoredArtist)
}

@MainActor
@Observable
final class AppViewModel {
    var song: SongDocument?
    var isLoading = false
    var errorMessage: String?
    var fontSize: Double = 15
    var transposeSemitones: Int = 0
    var selectedInstrument: InstrumentKind = .guitar
    var columnCount: Int = 2
    var hideTablature: Bool = false

    var recentSongs: [StoredSongSummary] = []
    var artists: [StoredArtist] = []
    var searchQuery: String = ""
    var searchResults: LibrarySearchResults = LibrarySearchResults(artists: [], songs: [])
    var isSpotlightPresented = false
    var isReaderTitleHidden = false
    var path: [LibraryRoute] = []

    private let client = CifraClubClient()
    private let parser = CifraClubParser()
    private let store: SongStore

    init(store: SongStore? = nil) {
        do {
            self.store = try store ?? SongStore()
            refreshLibrary()
        } catch {
            // Fallback in-memory temp DB if Application Support fails.
            let temp = FileManager.default.temporaryDirectory
                .appendingPathComponent("mac-cifras-fallback.sqlite")
            self.store = try! SongStore(databaseURL: temp)
            errorMessage = error.localizedDescription
            refreshLibrary()
        }
    }

    var windowTitle: String {
        if let song {
            return "\(song.artist) — \(song.title)"
        }
        if case .artist(let artist) = path.last {
            return artist.name
        }
        return "Mac Cifras"
    }


    var displayedKey: String {
        guard let song else { return "" }
        return Transpose.key(song.key, by: transposeSemitones)
    }

    var instrumentsForPicker: [InstrumentKind] {
        if let available = song?.availableInstruments, !available.isEmpty {
            return available
        }
        return InstrumentKind.allCases.filter { $0 != .unknown }
    }

    var isReading: Bool {
        song != nil
    }

    func refreshLibrary() {
        do {
            recentSongs = try store.recentSongs()
            artists = try store.artists()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func goHome() {
        isSpotlightPresented = false
        isReaderTitleHidden = false
        song = nil
        transposeSemitones = 0
        path.removeAll()
        refreshLibrary()
    }

    func openSearch() {
        searchQuery = ""
        searchResults = LibrarySearchResults(artists: [], songs: [])
        isSpotlightPresented = true
    }

    func closeSearch() {
        isSpotlightPresented = false
        searchQuery = ""
        searchResults = LibrarySearchResults(artists: [], songs: [])
    }

    func openArtist(_ artist: StoredArtist) {
        isSpotlightPresented = false
        isReaderTitleHidden = false
        song = nil
        path = [.artist(artist)]
    }

    func openArtistForCurrentSong() {
        guard let song else { return }
        do {
            if let artist = try store.artist(named: song.artist) {
                openArtist(artist)
            } else {
                errorMessage = "Artista não encontrado na biblioteca."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func openStoredSong(_ summary: StoredSongSummary) {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let document = try store.loadSong(id: summary.id)
            if hasBrokenLineBreaks(document) || needsTablatureReparse(document) {
                // Older cached parses stripped newlines / lacked tablature markers.
                Task { await load(from: summary.sourceURL.absoluteString) }
                return
            }
            try store.touch(songID: summary.id)
            present(document)
            path.removeAll()
            refreshLibrary()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func hasBrokenLineBreaks(_ document: SongDocument) -> Bool {
        let breaks = document.tokens.reduce(into: 0) { count, token in
            if case .lineBreak = token.kind { count += 1 }
        }
        let textChars = document.tokens.reduce(into: 0) { count, token in
            switch token.kind {
            case .text(let value), .tablatureText(let value):
                count += value.count
            default:
                break
            }
        }
        // A real cifra almost always has many line breaks. Zero/few with lots of text = broken cache.
        return breaks < 3 && textChars > 80
    }

    /// Cached songs that still store tab as plain text need a re-fetch to mark tablature tokens.
    private func needsTablatureReparse(_ document: SongDocument) -> Bool {
        let hasMarked = document.tokens.contains(where: \.isTablature)
        if hasMarked { return false }
        return document.tokens.contains { token in
            guard case .text(let value) = token.kind else { return false }
            return value.range(of: #"^[EADGBCe]\|"#, options: .regularExpression) != nil
        }
    }

    func load(from rawURL: String) async {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            let (html, url) = try await client.fetchHTML(from: trimmed)
            let document = try parser.parse(html: html, sourceURL: url)
            _ = try store.upsert(song: document)
            present(document)
            path.removeAll()
            refreshLibrary()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func pasteAndOpen() async {
        guard let pasted = NSPasteboard.general.string(forType: .string) else {
            errorMessage = "A área de transferência está vazia."
            return
        }
        let trimmed = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard looksLikeCifraClubURL(trimmed) else {
            errorMessage = "Cole um link do Cifra Club."
            return
        }
        await load(from: trimmed)
    }

    func handlePaste(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard looksLikeCifraClubURL(trimmed) else {
            errorMessage = "Cole um link do Cifra Club."
            return
        }
        await load(from: trimmed)
    }

    /// Reads the current Safari tab and opens it if it's a Cifra Club page.
    func openFromSafari() async {
        NSApp.activate(ignoringOtherApps: true)
        do {
            let urlString = try SafariBridge.frontCifraClubURLString()
            await load(from: urlString)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Handles `maccifras://open?url=...` and direct Cifra Club links.
    func openIncomingURL(_ url: URL) async {
        guard let cifraURL = IncomingURLParser.cifraURLString(from: url) else {
            errorMessage = "Link inválido. Use uma URL do Cifra Club."
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        await load(from: cifraURL)
    }

    func updateSearch() {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            searchResults = LibrarySearchResults(artists: [], songs: [])
            return
        }
        do {
            searchResults = try store.search(query)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func songs(for artist: StoredArtist) -> [StoredSongSummary] {
        do {
            return try store.songs(forArtistID: artist.id)
        } catch {
            errorMessage = error.localizedDescription
            return []
        }
    }

    func transpose(_ delta: Int) {
        transposeSemitones = max(-11, min(11, transposeSemitones + delta))
    }

    func resetTranspose() {
        transposeSemitones = 0
    }

    func increaseFont() {
        fontSize = min(28, fontSize + 1)
    }

    func decreaseFont() {
        fontSize = max(11, fontSize - 1)
    }

    func displayName(for chordName: String) -> String {
        Transpose.chord(chordName, by: transposeSemitones)
    }

    func chord(for bodyName: String) -> Chord? {
        song?.chord(named: bodyName)
    }

    private func present(_ document: SongDocument) {
        song = document
        transposeSemitones = 0
        isReaderTitleHidden = false
        if let preferred = document.availableInstruments.first {
            selectedInstrument = preferred
        } else {
            selectedInstrument = .guitar
        }
    }

    private func looksLikeCifraClubURL(_ value: String) -> Bool {
        let lower = value.lowercased()
        return lower.contains("cifraclub.com") || lower.contains("cifraclub.com.br")
    }
}
