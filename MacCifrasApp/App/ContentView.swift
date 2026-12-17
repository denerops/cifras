import SwiftUI

struct ContentView: View {
    @State private var model = AppViewModel()
    @State private var spotify = SpotifyPlaybackModel()
    @State private var isControlsPresented = false
    @State private var isHelpPresented = false
    @State private var isTunerPresented = false
    @State private var tuner = TunerEngine()

    var body: some View {
        detailStack
            .environment(model.chordShapeSelection)
            .tint(AppTheme.accent)
            .containerBackground(for: .window) {
                AmbientBackground()
            }
            // Keep windowed toolbar as-is; in fullscreen hide it until the cursor
            // reaches the top (avoids the opaque NSToolbar band macOS forces).
            .windowToolbarFullScreenVisibility(.onHover)
            .overlay(alignment: .bottom) {
                VStack(spacing: 10) {
                    performanceBar
                    miniMetronomeOverlay
                }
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
            .animation(.smooth(duration: 0.2), value: showsMiniMetronome)
            .animation(.smooth(duration: 0.22), value: isControlsPresented)
            .animation(.smooth(duration: 0.2), value: model.isLoading)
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
                    isControlsPresented = false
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
                    onToggleSidebar: toggleControls,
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

    private var detailStack: some View {
        NavigationStack {
            detailRoot
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(model.windowTitle)
                .toolbar(removing: .title)
                .toolbar(removing: .sidebarToggle)
                .toolbar { toolbarContent }
                .toolbarBackground(.hidden, for: .windowToolbar)
                .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
                .overlay { loadingOverlay }
                .overlay { controlsOverlay }
                .overlay { spotlightOverlay }
        }
    }

    /// Floats over the cifra — never resizes the reader layout.
    @ViewBuilder
    private var controlsOverlay: some View {
        if model.isReading && isControlsPresented {
            ZStack(alignment: .leading) {
                Color.black.opacity(0.28)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.snappy(duration: 0.22)) {
                            isControlsPresented = false
                        }
                    }
                    .transition(.opacity)

                ReaderControlsInspector(model: model) {
                    withAnimation(.snappy(duration: 0.22)) {
                        isControlsPresented = false
                    }
                }
                .padding(.top, 10)
                .padding(.bottom, 14)
                .padding(.leading, 12)
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
            .zIndex(8)
        }
    }

    private var showsHomeButton: Bool {
        model.isReading || model.path.last != nil
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            titleLabel
                .opacity(model.isReading && model.isReaderTitleHidden ? 0 : 1)
                .animation(.smooth(duration: 0.2), value: model.isReaderTitleHidden)
        }
        .sharedBackgroundVisibility(.hidden)

        if model.isReading {
            ToolbarItem(placement: .navigation) {
                Button {
                    toggleControls()
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .help("Controles da cifra (M)")
                .accessibilityLabel("Controles da cifra")
                .accessibilityAddTraits(isControlsPresented ? [.isSelected] : [])
            }
        }

        if showsArtistBackButton {
            ToolbarItem(placement: .navigation) {
                Button {
                    if model.isReading {
                        model.closeReader()
                    } else {
                        model.path.removeAll()
                    }
                } label: {
                    Image(systemName: "chevron.left")
                }
                .help(model.isReading ? "Voltar à lista" : "Voltar")
            }
        }

        if showsHomeButton {
            ToolbarItem(placement: .navigation) {
                Button {
                    model.goHome()
                } label: {
                    Image(systemName: "house")
                }
                .help("Página inicial (⌘I)")
            }
        }

        if !model.activeArtistDownloads.isEmpty {
            ToolbarItem(placement: .primaryAction) {
                ArtistDownloadToolbarItem(downloads: model.activeArtistDownloads)
            }
            .sharedBackgroundVisibility(.hidden)
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                model.openSearch()
            } label: {
                Image(systemName: "magnifyingglass")
            }
            .help("Buscar (⌥Space)")
            .accessibilityLabel("Buscar")
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                isHelpPresented = true
            } label: {
                Image(systemName: "questionmark.circle")
            }
            .help("Ajuda (H)")
            .accessibilityLabel("Ajuda")
        }
    }

    @ViewBuilder
    private var loadingOverlay: some View {
        if model.isLoading {
            SongLoadingOverlay(message: "Abrindo cifra…")
                .transition(.opacity)
                .zIndex(9)
        }
    }

    @ViewBuilder
    private var spotlightOverlay: some View {
        if model.isSpotlightPresented {
            SpotlightSearchView(model: model)
                .zIndex(10)
        }
    }

    private var showsMiniMetronome: Bool {
        model.metronome.isRunning && (!isControlsPresented || !model.isReading)
    }

    @ViewBuilder
    private var miniMetronomeOverlay: some View {
        if showsMiniMetronome {
            MetronomeBeatDotsView(
                beatCount: model.metronomeBeatsPerMeasure,
                currentBeat: model.metronome.currentBeat,
                isRunning: true,
                spacing: 10,
                downbeatSize: 12,
                beatSize: 10
            )
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            .padding(.bottom, 18)
            .allowsHitTesting(false)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
            .accessibilityAddTraits(.updatesFrequently)
            .accessibilityLabel(
                "Metrônomo, batida \(model.metronome.currentBeat) de \(model.metronomeBeatsPerMeasure)"
            )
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
        model.path.last != nil
    }

    @ViewBuilder
    private var performanceBar: some View {
        if model.isReading,
           let index = model.performanceIndex,
           model.performanceSongs.count > 1 {
            HStack(spacing: 14) {
                Button {
                    model.openPerformanceSong(offset: -1)
                } label: {
                    Image(systemName: "backward.fill")
                }
                .disabled(index == 0)
                .help("Música anterior")
                .accessibilityLabel("Música anterior")

                VStack(spacing: 1) {
                    Text("\(index + 1) de \(model.performanceSongs.count)")
                        .font(.caption.weight(.bold).monospacedDigit())
                    if let name = model.performancePlaylistName {
                        Text(name)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Button {
                    model.openPerformanceSong(offset: 1)
                } label: {
                    Image(systemName: "forward.fill")
                }
                .disabled(index >= model.performanceSongs.count - 1)
                .help("Próxima música")
                .accessibilityLabel("Próxima música")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .glassEffect(.regular.interactive(), in: .capsule)
            .padding(.bottom, showsMiniMetronome ? 0 : 14)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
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
        } else if case .collection(let kind) = model.path.last {
            WindowTitleLabel(title: kind.title)
        } else {
            WindowTitleLabel(title: "Cifras")
        }
    }

    @ViewBuilder
    private var detailRoot: some View {
        ZStack {
            libraryRoot
                .opacity(model.isReading ? 0 : 1)
                .animation(nil, value: model.isReading)
                .allowsHitTesting(!model.isReading)
                .accessibilityHidden(model.isReading)
            if model.isReading {
                ReaderView(model: model, playback: spotify)
            }
        }
    }

    /// Stays mounted under the reader so a list keeps its scroll and search.
    @ViewBuilder
    private var libraryRoot: some View {
        if case .artist(let artist) = model.path.last {
            ArtistView(model: model, artist: artist)
        } else if case .playlist(let playlist) = model.path.last {
            PlaylistView(model: model, playlist: playlist)
        } else if case .collection(let kind) = model.path.last {
            SongCollectionView(model: model, kind: kind)
        } else {
            HomeView(model: model)
        }
    }

    private func toggleControls() {
        guard model.isReading else { return }
        withAnimation(.snappy(duration: 0.22)) {
            isControlsPresented.toggle()
        }
    }
}
