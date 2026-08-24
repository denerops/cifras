import SwiftUI

struct ContentView: View {
    @State private var model = AppViewModel()
    @State private var spotify = SpotifyPlaybackModel()
    @State private var columnVisibility: NavigationSplitViewVisibility = .detailOnly
    @State private var isHelpPresented = false
    @State private var isTunerPresented = false
    @State private var tuner = TunerEngine()

    var body: some View {
        mainSplit
            .environment(model.chordShapeSelection)
            .navigationSplitViewStyle(.balanced)
            .tint(AppTheme.accent)
            .containerBackground(for: .window) {
                AmbientBackground()
            }
            // Keep windowed toolbar as-is; in fullscreen hide it until the cursor
            // reaches the top (avoids the opaque NSToolbar band macOS forces).
            .windowToolbarFullScreenVisibility(.onHover)
            .overlay(alignment: .bottomLeading) {
                helpFab
                    .padding(.bottom, model.isReading ? 8 : 0)
            }
            .overlay(alignment: .bottomTrailing) {
                if model.isReading {
                    SpotifyMiniPlayerView(
                        playback: spotify,
                        song: model.song,
                        onConnect: {
                            Task { await spotify.connect(andSearch: model.song) }
                        }
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .overlay { tunerOverlay }
            .animation(.smooth(duration: 0.18), value: model.isSpotlightPresented)
            .animation(.smooth(duration: 0.2), value: model.isReading)
            .animation(.smooth(duration: 0.18), value: isTunerPresented)
            .animation(.smooth(duration: 0.2), value: model.activeArtistDownloads.map(\.completed))
            .frame(minWidth: 720, minHeight: 480)
            .sheet(isPresented: $isHelpPresented) {
                HelpSheetView()
            }
            .alert(
                "Não foi possível abrir",
                isPresented: errorPresented,
                actions: {
                    Button("OK", role: .cancel) {
                        model.errorMessage = nil
                    }
                },
                message: {
                    Text(model.errorMessage ?? "")
                }
            )
            .onChange(of: model.song?.id) { _, _ in
                spotify.bind(song: model.song)
            }
            .onChange(of: model.isReading) { _, isReading in
                if !isReading {
                    Task { await spotify.stopPlayback() }
                }
            }
            .onAppear {
                spotify.bind(song: model.song)
            }
            .onChange(of: spotify.isConnected) { _, connected in
                if connected {
                    model.fillMissingArtistArtwork()
                }
            }
            .modifier(
                AppNotificationHandlers(
                    model: model,
                    spotify: spotify,
                    onToggleSidebar: toggleSidebar,
                    onShowHelp: { isHelpPresented = true },
                    onShowTuner: { isTunerPresented = true }
                )
            )
            .keepDisplayAwake()
    }

    private var errorPresented: Binding<Bool> {
        Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )
    }

    private var mainSplit: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarPanel(model: model)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 320)
        } detail: {
            detailStack
        }
    }

    private var detailStack: some View {
        NavigationStack {
            detailRoot
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(model.windowTitle)
                .toolbar(removing: .title)
                .toolbar { toolbarContent }
                .toolbarBackground(.hidden, for: .windowToolbar)
                .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
                .overlay { loadingOverlay }
                .overlay { spotlightOverlay }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            titleLabel
                .opacity(model.isReading && model.isReaderTitleHidden ? 0 : 1)
                .animation(.smooth(duration: 0.2), value: model.isReaderTitleHidden)
        }
        .sharedBackgroundVisibility(.hidden)

        if showsArtistBackButton {
            ToolbarItem(placement: .navigation) {
                Button {
                    model.path.removeAll()
                } label: {
                    Image(systemName: "chevron.left")
                }
                .help("Voltar")
            }
        }

        ToolbarItem(placement: .navigation) {
            Button {
                model.goHome()
            } label: {
                Image(systemName: "house")
            }
            .help("Página inicial (⌘I)")
        }

        if showsHomeTunerButton {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isTunerPresented = true
                } label: {
                    Image(systemName: "tuningfork")
                }
                .help("Afinador (T)")
            }
        }

        if !model.activeArtistDownloads.isEmpty {
            ToolbarItem(placement: .primaryAction) {
                ArtistDownloadToolbarItem(downloads: model.activeArtistDownloads)
            }
            .sharedBackgroundVisibility(.hidden)
        }

        if model.isReading {
            ToolbarItem(placement: .primaryAction) {
                AddToPlaylistMenu(model: model)
            }
        }

        ToolbarItem(placement: .primaryAction) {
            KeepDisplayAwakeToolbarButton()
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                model.openSearch()
            } label: {
                Image(systemName: "magnifyingglass")
            }
            .help("Buscar (⌥Space)")
        }
    }

    private var helpFab: some View {
        Button {
            isHelpPresented = true
        } label: {
            Image(systemName: "questionmark.circle")
                .font(.title3.weight(.medium))
                .frame(width: 40, height: 40)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
        .help("Ajuda (H)")
        .padding(.leading, 16)
        .padding(.bottom, 16)
    }

    @ViewBuilder
    private var loadingOverlay: some View {
        if model.isLoading {
            ProgressView("Carregando cifra…")
                .padding(20)
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
        }
    }

    @ViewBuilder
    private var spotlightOverlay: some View {
        if model.isSpotlightPresented {
            SpotlightSearchView(model: model)
                .zIndex(10)
        }
    }

    @ViewBuilder
    private var tunerOverlay: some View {
        if isTunerPresented {
            TunerSheetView(engine: tuner) {
                isTunerPresented = false
            }
            .zIndex(20)
        }
    }

    private var showsArtistBackButton: Bool {
        !model.isReading && model.path.last != nil
    }

    /// Tuning-fork in the window toolbar only on the library home screen.
    private var showsHomeTunerButton: Bool {
        !model.isReading && model.path.isEmpty
    }

    @ViewBuilder
    private var titleLabel: some View {
        if let song = model.song {
            WindowTitleLabel(
                title: song.title,
                artistName: song.artist,
                onArtistTap: { model.openArtistForCurrentSong() }
            )
        } else if case .artist(let artist) = model.path.last {
            WindowTitleLabel(title: artist.name)
        } else if case .playlist(let playlist) = model.path.last {
            WindowTitleLabel(title: playlist.name)
        } else {
            WindowTitleLabel(title: "Mac Cifras")
        }
    }

    @ViewBuilder
    private var detailRoot: some View {
        if model.isReading {
            ReaderView(model: model, playback: spotify)
        } else if case .artist(let artist) = model.path.last {
            ArtistView(model: model, artist: artist)
        } else if case .playlist(let playlist) = model.path.last {
            PlaylistView(model: model, playlist: playlist)
        } else {
            HomeView(model: model)
        }
    }

    private func toggleSidebar() {
        withAnimation(.snappy(duration: 0.22)) {
            columnVisibility = columnVisibility == .detailOnly ? .all : .detailOnly
        }
    }
}
