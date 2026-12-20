import AppKit
import Foundation
import MacCifrasCore

// CifraDump: resumable, rate-limited bulk downloader for the Mac library.
//
// Reuses MacCifrasCore exactly like the app (CifraClubClient + CifraClubParser
// + SongStore), one request at a time, with a minimum interval between
// requests. A 403 (Akamai block) aborts the whole run; 429/503 back off and
// retry. Re-running the same command resumes where the previous one stopped,
// because progress is the library database itself.
//
// Usage:
//   CifraDump status [--db PATH]
//   CifraDump trending [--pages N] [--db PATH]
//   CifraDump sync <slug...> [--db PATH] [--delay-ms N]
//   CifraDump sync-all [--db PATH] [--delay-ms N]
//   CifraDump dump <slug...> [--limit N] [--db PATH] [--delay-ms N]
//   CifraDump dump-trending --artists N [--include-known] [--limit N] [--db PATH]

private func log(_ message: String) {
    let stamp = DateFormatter.cifraDumpStamp.string(from: Date())
    let line = "[\(stamp)] \(message)\n"
    FileHandle.standardOutput.write(Data(line.utf8))
}

private extension DateFormatter {
    static let cifraDumpStamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()
}

private enum DumpError: Error {
    case blocked(status: Int, url: String)
    case emptyCatalog(slug: String)
    case artistNotCreated(slug: String)
    case appRunning
    case usage(String)

    var message: String {
        switch self {
        case .blocked(let status, let url):
            return "BLOQUEADO pelo Cifra Club (HTTP \(status)) em \(url). Parando tudo para não piorar o bloqueio; tente de novo em algumas horas."
        case .emptyCatalog(let slug):
            return "Catálogo vazio para \(slug)."
        case .artistNotCreated(let slug):
            return "Não consegui criar o artista \(slug) na biblioteca."
        case .appRunning:
            return "O app Cifras está aberto. Feche-o antes do dump (ele escreveria no mesmo banco) ou use --allow-running."
        case .usage(let text):
            return text
        }
    }
}

/// Minimum interval between request starts; also counts requests of this run.
private actor Throttle {
    let delayNanoseconds: UInt64
    private var lastStart: Date?
    private(set) var count = 0

    init(delayMs: Int) {
        delayNanoseconds = UInt64(max(0, delayMs)) * 1_000_000
    }

    func wait() async {
        if let lastStart, delayNanoseconds > 0 {
            let elapsed = Date().timeIntervalSince(lastStart)
            let remaining = Double(delayNanoseconds) / 1_000_000_000 - elapsed
            if remaining > 0 {
                try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
            }
        }
        lastStart = Date()
        count += 1
    }
}

private struct Options {
    var command: String = ""
    var slugs: [String] = []
    var dbPath: String?
    var delayMs = 1000
    var limit = 0 // 0 = sem limite por artista
    var pages = 2
    var artists = 0
    var includeKnown = false
    var allowRunning = false
    var noBackup = false

    static func parse(_ args: [String]) throws -> Options {
        var o = Options()
        var i = 0
        func value() throws -> String {
            i += 1
            guard i < args.count else { throw DumpError.usage("Flag sem valor em: \(args.joined(separator: " "))") }
            return args[i]
        }
        while i < args.count {
            let a = args[i]
            switch a {
            case "status", "trending", "sync", "sync-all", "dump", "dump-trending":
                if o.command.isEmpty { o.command = a } else { o.slugs.append(a) }
            case "--db": o.dbPath = try value()
            case "--delay-ms": o.delayMs = try Int(value()) ?? o.delayMs
            case "--limit": o.limit = try Int(value()) ?? o.limit
            case "--pages": o.pages = try Int(value()) ?? o.pages
            case "--artists": o.artists = try Int(value()) ?? o.artists
            case "--include-known": o.includeKnown = true
            case "--allow-running": o.allowRunning = true
            case "--no-backup": o.noBackup = true
            case "-h", "--help":
                throw DumpError.usage(Self.help)
            default:
                if o.command.isEmpty {
                    throw DumpError.usage("Comando desconhecido: \(a)\n\(Self.help)")
                }
                o.slugs.append(a)
            }
            i += 1
        }
        guard !o.command.isEmpty else { throw DumpError.usage(Self.help) }
        if (o.command == "sync" || o.command == "dump"), o.slugs.isEmpty {
            throw DumpError.usage("\(o.command) precisa de pelo menos um slug. Ex.: CifraDump dump raul-seixas\n\(Self.help)")
        }
        if o.command == "dump-trending", o.artists <= 0 {
            throw DumpError.usage("dump-trending precisa de --artists N. Ex.: CifraDump dump-trending --artists 3\n\(Self.help)")
        }
        return o
    }

    static let help = """
    Uso: CifraDump <comando> [opções] [slugs...]
      status                          contagens por artista e pendências (sem rede)
      trending [--pages N]            artistas "em alta" do Explorar, marca quem já está na biblioteca
      sync <slug...>                  sincroniza o catálogo completo (todas as páginas)
      sync-all                        sincroniza o catálogo de todos os artistas da biblioteca
      dump <slug...> [--limit N]      sincroniza e baixa as cifras que faltam
      dump-trending --artists N       baixa os N primeiros artistas em alta que faltam
    Opções: --db PATH  --delay-ms N (padrão 1000)  --limit N  --pages N  --include-known  --allow-running  --no-backup
    """
}

@MainActor
private final class Dump {
    private let options: Options
    private let store: SongStore
    private let library: SongLibrary
    private let client = CifraClubClient()
    private let throttle: Throttle
    private var didBackup = false
    private var totalSaved = 0
    private var totalFailed = 0

    init(options: Options) throws {
        self.options = options
        let dbURL: URL
        if let dbPath = options.dbPath {
            dbURL = URL(fileURLWithPath: dbPath)
        } else {
            dbURL = try SongStore.defaultDatabaseURL()
        }
        store = try SongStore(databaseURL: dbURL)
        library = SongLibrary(store: store)
        throttle = Throttle(delayMs: options.delayMs)
    }

    // MARK: - Safety

    private func requireAppClosed() throws {
        guard !options.allowRunning else { return }
        let running = NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "br.com.maccifras.app"
        }
        if running { throw DumpError.appRunning }
    }

    /// Snapshot of db (+wal/shm) taken once, right before the first write of the run.
    private func backupOnce() {
        guard !didBackup, !options.noBackup else { didBackup = true; return }
        didBackup = true
        guard let dbURL = try? SongStore.defaultDatabaseURL(), options.dbPath == nil else { return }
        let fm = FileManager.default
        let stamp = DateFormatter.cifraDumpStamp.string(from: Date()).replacingOccurrences(of: ":", with: "")
        let day = DateFormatter.cifraDumpDay.string(from: Date())
        let dir = dbURL.deletingLastPathComponent().appendingPathComponent("backups", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        for suffix in ["", "-wal", "-shm"] {
            let src = URL(fileURLWithPath: dbURL.path + suffix)
            if fm.fileExists(atPath: src.path) {
                let dst = dir.appendingPathComponent("library-\(day)-\(stamp).sqlite\(suffix)")
                try? fm.copyItem(at: src, to: dst)
            }
        }
        log("Backup do banco em \(dir.path)/library-\(day)-\(stamp).sqlite")
    }

    // MARK: - Network (throttled, with backoff)

    private func httpStatus(of error: Error) -> Int? {
        if let e = error as? CifraClubClientError, case .httpStatus(let code) = e { return code }
        return nil
    }

    /// One throttled fetch operation (usually one request through SongLibrary).
    private func throttled<T>(_ what: String, _ op: () async throws -> T) async throws -> T {
        var lastError: Error?
        let backoffs: [UInt64] = [5, 15, 45]
        for attempt in 0...3 {
            await throttle.wait()
            do {
                return try await op()
            } catch let e as DumpError {
                throw e
            } catch let parserError as CifraClubParserError {
                // Deterministic (letra/partitura sem corpo de cifra): repetir a
                // mesma página só queima requisições.
                throw parserError
            } catch {
                lastError = error
                let status = httpStatus(of: error)
                if status == 403 {
                    throw DumpError.blocked(status: 403, url: what)
                }
                if status == 429 || status == 503 || status == 500 {
                    if attempt == 3 { throw DumpError.blocked(status: status ?? 429, url: what) }
                    let wait = backoffs[attempt]
                    log("HTTP \(status ?? -1) em \(what); aguardando \(wait)s (tentativa \(attempt + 2)/4)…")
                    try? await Task.sleep(nanoseconds: wait * 1_000_000_000)
                    continue
                }
                if attempt == 3 { throw error }
                log("Falha em \(what): \(error.localizedDescription); tentando de novo…")
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
        throw lastError ?? DumpError.usage("Falha desconhecida em \(what)")
    }

    // MARK: - Artist resolution

    private func storedArtist(slug: String) -> StoredArtist? {
        (try? store.artists())?.first { $0.slug == slug }
    }

    /// Finds the artist by slug, creating it via its first catalog song when new.
    private func ensureArtist(slug: String) async throws -> StoredArtist {
        if let existing = storedArtist(slug: slug) { return existing }

        let listURL = CifraClubParser.artistSongsListURL(slug: slug)
        let (html, base) = try await throttled(listURL.absoluteString) {
            try await client.fetchHTML(from: listURL.absoluteString)
        }
        let entries = CifraClubParser().parseArtistSongList(html: html, artistSlug: slug, baseURL: base)
        guard let first = entries.first else { throw DumpError.emptyCatalog(slug: slug) }

        backupOnce()
        _ = try await throttled(first.sourceURL.absoluteString) {
            try await library.storeRemote(urlString: first.sourceURL.absoluteString)
        }
        guard let created = storedArtist(slug: slug) else {
            throw DumpError.artistNotCreated(slug: slug)
        }
        if created.name == "Artista desconhecido" {
            log("AVISO: \(slug) foi criado como \"Artista desconhecido\" (a página não informou o artista).")
        }
        log("Artista novo na biblioteca: \(created.name) (\(slug))")
        return created
    }

    // MARK: - Commands

    func run() async throws {
        switch options.command {
        case "status": try runStatus()
        case "trending": try await runTrending()
        case "sync": try await runSync(slugs: options.slugs)
        case "sync-all":
            let slugs = ((try? store.artists()) ?? []).compactMap(\.slug)
            try await runSync(slugs: slugs)
        case "dump": try await runDump(slugs: options.slugs)
        case "dump-trending": try await runDumpTrending()
        default: throw DumpError.usage(Options.help)
        }
        let requests = await throttle.count
        log("Fim: \(totalSaved) cifras baixadas, \(totalFailed) falhas, ~\(requests) esperas de throttle nesta execução.")
    }

    private func runStatus() throws {
        let artists = try store.artists()
        var totalPending = 0
        var totalDownloaded = 0
        var rows: [(name: String, slug: String, downloaded: Int, pending: Int, catalog: Int)] = []
        for artist in artists {
            let list = (try? store.songList(forArtistID: artist.id)) ?? []
            let pending = list.filter { !$0.isDownloaded }.count
            totalPending += pending
            totalDownloaded += artist.songCount
            rows.append((artist.name, artist.slug ?? "-", artist.songCount, pending, artist.catalogCount))
        }
        rows.sort { $0.pending > $1.pending }
        print("Biblioteca: \(artists.count) artistas, \(totalDownloaded) cifras baixadas, \(totalPending) pendências de catálogo.")
        for r in rows where r.pending > 0 {
            print("  \(r.name) (\(r.slug)): \(r.pending) pendentes de \(r.catalog) no catálogo, \(r.downloaded) baixadas")
        }
        let complete = rows.filter { $0.pending == 0 }.count
        print("Artistas completos pelo catálogo atual: \(complete)/\(artists.count)")
    }

    private func trendingSlugs() async throws -> [String] {
        let reserved: Set<String> = [
            "explorar", "letra", "estilos", "novidades", "videos", "afinador", "metronomo",
            "dicionario-de-acordes", "enviar", "pedir-videoaula", "ajuda", "academy",
        ]
        var ordered: [String] = []
        var seen = Set<String>()
        for page in 1...max(1, options.pages) {
            let url = page == 1
                ? URL(string: "https://www.cifraclub.com.br/explorar/artistas/")!
                : URL(string: "https://www.cifraclub.com.br/explorar/artistas/?page=\(page)")!
            let (html, _) = try await throttled(url.absoluteString) {
                try await client.fetchHTML(url: url)
            }
            guard let regex = try? NSRegularExpression(
                pattern: #"href=["'](/([a-zA-Z0-9_-]+)/)["']"#, options: [.caseInsensitive]
            ) else { continue }
            let ns = html as NSString
            regex.enumerateMatches(in: html, options: [], range: NSRange(location: 0, length: ns.length)) { match, _, _ in
                guard let match, match.numberOfRanges > 2 else { return }
                let slug = ns.substring(with: match.range(at: 2)).lowercased()
                guard !reserved.contains(slug), seen.insert(slug).inserted else { return }
                ordered.append(slug)
            }
        }
        return ordered
    }

    private func runTrending() async throws {
        let slugs = try await trendingSlugs()
        guard !slugs.isEmpty else {
            print("Nenhum artista encontrado em /explorar/artistas/ (layout mudou?)")
            return
        }
        for (index, slug) in slugs.enumerated() {
            if let artist = storedArtist(slug: slug) {
                let list = (try? store.songList(forArtistID: artist.id)) ?? []
                let pending = list.filter { !$0.isDownloaded }.count
                print("\(index + 1). \(slug) — na biblioteca: \(artist.songCount) baixadas, \(pending) pendentes")
            } else {
                print("\(index + 1). \(slug) — NOVO (não está na biblioteca)")
            }
        }
    }

    private func runSync(slugs: [String]) async throws {
        try requireAppClosed()
        for slug in slugs {
            do {
                let artist = try await ensureArtist(slug: slug)
                backupOnce()
                let ok = try await throttled("sync \(slug)") {
                    await library.syncArtistCatalogIfNeeded(artist: artist, force: true)
                }
                let after = storedArtist(slug: slug)
                log("sync \(slug): \(ok ? "ok" : "FALHOU") — catálogo \(after?.catalogCount ?? -1), baixadas \(after?.songCount ?? -1)")
            } catch let e as DumpError {
                if case .blocked = e { throw e }
                totalFailed += 1
                log("✗ sync \(slug): \(e.message) (seguindo para o próximo)")
            } catch {
                totalFailed += 1
                log("✗ sync \(slug): \(error.localizedDescription) (seguindo para o próximo)")
            }
        }
    }

    private func downloadPending(artist: StoredArtist) async throws {
        let list = try store.songList(forArtistID: artist.id)
        var pending = list.filter { !$0.isDownloaded }
        // Mais tocadas primeiro: as que a banda já conhece; o resto por hits/semana.
        pending.sort {
            let a = $0.featuredRank ?? Int.max
            let b = $1.featuredRank ?? Int.max
            if a != b { return a < b }
            return ($0.hitsWeek ?? 0) > ($1.hitsWeek ?? 0)
        }
        if options.limit > 0 { pending = Array(pending.prefix(options.limit)) }
        guard !pending.isEmpty else {
            log("\(artist.name): nada pendente.")
            return
        }
        backupOnce()
        log("\(artist.name): baixando \(pending.count) pendentes (de \(list.count) no catálogo)…")
        for (index, item) in pending.enumerated() {
            if (try? store.songID(forSourceURL: item.sourceURL)) != nil { continue }
            do {
                _ = try await throttled(item.sourceURL.absoluteString) {
                    try await library.storeRemote(urlString: item.sourceURL.absoluteString)
                }
                totalSaved += 1
                log("  ✓ \(index + 1)/\(pending.count) \(item.title)")
            } catch let e as DumpError {
                throw e
            } catch {
                totalFailed += 1
                log("  ✗ \(index + 1)/\(pending.count) \(item.title): \(error.localizedDescription)")
            }
        }
    }

    private func runDump(slugs: [String]) async throws {
        try requireAppClosed()
        for slug in slugs {
            do {
                let artist = try await ensureArtist(slug: slug)
                backupOnce()
                _ = try await throttled("sync \(slug)") {
                    await library.syncArtistCatalogIfNeeded(artist: artist, force: true)
                }
                guard let refreshed = storedArtist(slug: slug) else { continue }
                try await downloadPending(artist: refreshed)
            } catch let e as DumpError {
                if case .blocked = e { throw e }
                totalFailed += 1
                log("✗ \(slug): \(e.message) (seguindo para o próximo)")
            } catch {
                totalFailed += 1
                log("✗ \(slug): \(error.localizedDescription) (seguindo para o próximo)")
            }
        }
    }

    private func runDumpTrending() async throws {
        try requireAppClosed()
        let slugs = try await trendingSlugs()
        var targets: [String] = []
        for slug in slugs {
            let known = storedArtist(slug: slug) != nil
            if known, !options.includeKnown { continue }
            targets.append(slug)
            if targets.count >= options.artists { break }
        }
        guard !targets.isEmpty else {
            log("Nenhum artista em alta para baixar (todos já estão na biblioteca?).")
            return
        }
        log("Em alta selecionados: \(targets.joined(separator: ", "))")
        try await runDump(slugs: targets)
    }
}

private extension DateFormatter {
    static let cifraDumpDay: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f
    }()
}

@main
struct CifraDumpMain {
    static func main() async {
        do {
            let argv: [String] = Array(CommandLine.arguments.dropFirst())
            let options = try Options.parse(argv)
            let dump = try Dump(options: options)
            try await dump.run()
        } catch let e as DumpError {
            FileHandle.standardError.write(Data("CifraDump: \(e.message)\n".utf8))
            if case .blocked = e { exit(2) }
            exit(1)
        } catch {
            FileHandle.standardError.write(Data("CifraDump: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
}

