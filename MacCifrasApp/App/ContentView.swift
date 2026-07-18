import SwiftUI

struct ContentView: View {
    @State private var model = AppViewModel()
    @State private var columnVisibility: NavigationSplitViewVisibility = .detailOnly

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarPanel(model: model)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 320)
        } detail: {
            NavigationStack {
                detailRoot
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .navigationTitle(model.windowTitle)
                    .toolbar(removing: .title)
                    .toolbar {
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
                            .help("Página inicial")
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
                    // Keep title bar transparent on every screen (home / artist / reader).
                    .toolbarBackground(.hidden, for: .windowToolbar)
                    .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
                    .overlay {
                        if model.isLoading {
                            ProgressView("Carregando cifra…")
                                .padding(20)
                                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
                        }
                    }
                    .overlay {
                        if model.isSpotlightPresented {
                            SpotlightSearchView(model: model)
                                .zIndex(10)
                        }
                    }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .tint(AppTheme.accent)
        .containerBackground(for: .window) {
            AmbientBackground()
        }
        .animation(.smooth(duration: 0.18), value: model.isSpotlightPresented)
        .frame(minWidth: 720, minHeight: 480)
        .alert(
            "Não foi possível abrir",
            isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                model.errorMessage = nil
            }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .onReceive(NotificationCenter.default.publisher(for: .macCifrasPasteAndOpen)) { _ in
            Task { await model.pasteAndOpen() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .macCifrasIncreaseFont)) { _ in
            model.increaseFont()
        }
        .onReceive(NotificationCenter.default.publisher(for: .macCifrasDecreaseFont)) { _ in
            model.decreaseFont()
        }
        .onReceive(NotificationCenter.default.publisher(for: .macCifrasOpenSearch)) { _ in
            model.openSearch()
        }
        .onReceive(NotificationCenter.default.publisher(for: .macCifrasGoHome)) { _ in
            model.goHome()
        }
        .onReceive(NotificationCenter.default.publisher(for: .macCifrasOpenFromSafari)) { _ in
            Task { await model.openFromSafari() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .macCifrasOpenIncomingURL)) { notification in
            guard let url = notification.object as? URL else { return }
            Task { await model.openIncomingURL(url) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .macCifrasToggleSidebar)) { _ in
            toggleSidebar()
        }
    }

    private var showsArtistBackButton: Bool {
        !model.isReading && model.path.last != nil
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
        } else {
            WindowTitleLabel(title: "Mac Cifras")
        }
    }

    @ViewBuilder
    private var detailRoot: some View {
        if model.isReading {
            ReaderView(model: model)
        } else if case .artist(let artist) = model.path.last {
            ArtistView(model: model, artist: artist)
        } else {
            HomeView(model: model)
        }
    }

    private func toggleSidebar() {
        withAnimation(.smooth(duration: 0.2)) {
            columnVisibility = columnVisibility == .detailOnly ? .all : .detailOnly
        }
    }
}
