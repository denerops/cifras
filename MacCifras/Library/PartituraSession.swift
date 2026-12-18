import Foundation
import Observation

/// Loads the partituras of the open cifra and keeps the one on screen.
@MainActor
@Observable
public final class PartituraSession {
    public private(set) var versions: [PartituraVersion] = []
    public private(set) var partitura: Partitura?
    public private(set) var selectedVersionID: Int?
    public private(set) var isLoadingScore = false
    public private(set) var errorMessage: String?
    public var isShowing = false

    public var hasVersions: Bool { !versions.isEmpty }

    private var songURL: URL?
    private var pageURL: URL?
    private var catalogTask: Task<Void, Never>?
    private var scoreTask: Task<Void, Never>?
    private var cache: [Int: Partitura] = [:]
    private let client = CifraClubPartituraClient()

    public init() {}

    public func prepare(songURL: URL) {
        guard self.songURL != songURL else { return }
        clear()
        self.songURL = songURL
        pageURL = PartituraCatalog.pageURL(for: songURL)
        catalogTask = Task { [weak self] in
            await self?.loadCatalog()
        }
    }

    public func clear() {
        catalogTask?.cancel()
        scoreTask?.cancel()
        songURL = nil
        pageURL = nil
        versions = []
        partitura = nil
        selectedVersionID = nil
        isLoadingScore = false
        errorMessage = nil
        isShowing = false
        cache = [:]
    }

    public func toggle() {
        if isShowing {
            isShowing = false
            return
        }
        isShowing = true
        guard partitura == nil else { return }
        loadSelected()
    }

    public func select(versionID: Int) {
        guard versionID != selectedVersionID || partitura == nil else { return }
        selectedVersionID = versionID
        partitura = cache[versionID]
        errorMessage = nil
        isShowing = true
        if partitura == nil {
            loadSelected()
        }
    }

    private func loadCatalog() async {
        guard let songURL else { return }
        do {
            let found = try await client.fetchVersions(songURL: songURL)
            guard !Task.isCancelled, self.songURL == songURL else { return }
            versions = found
            selectedVersionID = found.first?.id
        } catch {
            guard !Task.isCancelled else { return }
            versions = []
        }
    }

    private func loadSelected() {
        guard let version = versions.first(where: { $0.id == selectedVersionID }) ?? versions.first else {
            errorMessage = "Esta música não tem partitura no Cifra Club."
            return
        }
        selectedVersionID = version.id
        if let cached = cache[version.id] {
            partitura = cached
            errorMessage = nil
            return
        }
        let referer = pageURL
        scoreTask?.cancel()
        isLoadingScore = true
        errorMessage = nil
        scoreTask = Task { [weak self] in
            await self?.download(version, referer: referer)
        }
    }

    private func download(_ version: PartituraVersion, referer: URL?) async {
        defer { isLoadingScore = false }
        do {
            let data = try await client.download(version, referer: referer ?? version.downloadURL)
            guard !Task.isCancelled else { return }
            let parsed = try GuitarProReader.partitura(from: data)
            guard !Task.isCancelled else { return }
            cache[version.id] = parsed
            if selectedVersionID == version.id {
                partitura = parsed
                errorMessage = nil
            }
        } catch {
            guard !Task.isCancelled, selectedVersionID == version.id else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription
                ?? "Não consegui abrir esta partitura."
        }
    }
}
