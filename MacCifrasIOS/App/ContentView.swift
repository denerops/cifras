import MacCifrasCore
import SwiftUI
import UIKit

struct ContentView: View {
    @Bindable var model: AppViewModel
    @Bindable var spotify: SpotifyPlaybackModel
    @State private var tuner = TunerEngine()

    var body: some View {
        TabView(selection: $model.selectedTab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                LibraryNavigation(model: model, spotify: spotify, path: $model.homePath) {
                    HomeView(model: model)
                }
            }

            Tab("Artistas", systemImage: "person.2.fill", value: AppTab.artists) {
                LibraryNavigation(model: model, spotify: spotify, path: $model.artistsPath) {
                    ArtistsListView(model: model)
                }
            }

            Tab("Afinador", systemImage: "tuningfork", value: AppTab.tuner) {
                TunerSheetView(engine: tuner, embedded: true)
            }

            Tab("Buscar", systemImage: "magnifyingglass", value: AppTab.search) {
                LibraryNavigation(model: model, spotify: spotify, path: $model.searchPath) {
                    SearchView(model: model)
                }
            }

            Tab("Configurações", systemImage: "gearshape.fill", value: AppTab.settings) {
                NavigationStack {
                    SettingsView(model: model)
                }
            }
        }
        .tint(AppTheme.accent)
        .environment(model.chordShapeSelection)
        .overlay {
            if model.isLoading {
                ZStack {
                    Color.black.opacity(0.35).ignoresSafeArea()
                    ProgressView("Abrindo cifra…")
                        .padding(20)
                        .glassEffect(.regular, in: .rect(cornerRadius: 16))
                }
                .zIndex(3)
            }
        }
        .animation(.smooth(duration: 0.15), value: model.isLoading)
        .onChange(of: model.selectedTab) { _, tab in
            switch tab {
            case .home:
                model.showHomeRoot()
            case .search:
                model.showSearchRoot()
            case .tuner:
                model.metronome.stop()
                tuner.start()
            case .artists, .settings:
                break
            }
            if tab != .tuner, tuner.isRunning {
                tuner.stop()
            }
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
        .sheet(isPresented: $model.isOpenURLPresented) {
            OpenURLSheet(model: model)
        }
        .onChange(of: spotify.isConnected) { _, connected in
            if connected {
                model.fillMissingArtistArtwork()
            }
        }
    }

    private var errorPresented: Binding<Bool> {
        Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )
    }
}

private struct LibraryNavigation<Root: View>: View {
    @Bindable var model: AppViewModel
    @Bindable var spotify: SpotifyPlaybackModel
    @Binding var path: [LibraryRoute]
    @ViewBuilder var root: () -> Root

    var body: some View {
        NavigationStack(path: $path) {
            root()
                .navigationDestination(for: LibraryRoute.self) { route in
                    switch route {
                    case .artist(let artist):
                        ArtistView(model: model, artist: artist)
                    case .playlist(let playlist):
                        PlaylistView(model: model, playlist: playlist)
                    case .reader:
                        ReaderScreen(model: model, spotify: spotify)
                    }
                }
        }
        .onChange(of: path) { _, _ in
            model.syncReaderWithNavigationPath()
        }
    }
}

/// Pushed onto the main `NavigationStack` so the system edge-swipe back gesture works.
private struct ReaderScreen: View {
    @Bindable var model: AppViewModel
    @Bindable var spotify: SpotifyPlaybackModel
    @AppStorage("spotify.playerDocked") private var isPlayerDocked = false
    @AppStorage("hasSeenReaderControlsTip") private var hasSeenReaderControlsTip = false
    /// Starts hidden so the bar slides down (Dock-style) once the cifra appears.
    @State private var isTabBarHidden = true
    @State private var showsControlsTip = false

    var body: some View {
        ZStack {
            LibraryAtmosphere()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ReaderView(model: model, onEmptyTap: toggleTabBar)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if !isPlayerDocked {
                    SpotifyMiniPlayerView(
                        playback: spotify,
                        song: model.song,
                        onConnect: {
                            Task { await spotify.connect(andSearch: model.song) }
                        },
                        chrome: .bar,
                        isDocked: $isPlayerDocked
                    )
                }
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .background {
            ZStack {
                ReaderPopGestureEnabler()
                TabBarSlideEnabler(isHidden: isTabBarHidden)
            }
            .frame(width: 0, height: 0)
        }
        .overlay(alignment: .trailing) {
            Color.clear
                .frame(width: 22)
                .contentShape(Rectangle())
                .gesture(openControlsGesture)
        }
        .overlay(alignment: .topTrailing) {
            VStack(alignment: .trailing, spacing: 8) {
                Button {
                    model.isControlsPresented = true
                    dismissControlsTip()
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.body.weight(.semibold))
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Controles da cifra")

                if showsControlsTip {
                    Text("Controles: tom, metrônomo, favoritos")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 12))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                        .onTapGesture { dismissControlsTip() }
                }
            }
            .padding(.trailing, 14)
            .padding(.top, 8)
        }
        .overlay(alignment: .bottomTrailing) {
            if isPlayerDocked {
                SpotifyMiniPlayerView(
                    playback: spotify,
                    song: model.song,
                    onConnect: {
                        Task { await spotify.connect(andSearch: model.song) }
                    },
                    chrome: .dock,
                    isDocked: $isPlayerDocked
                )
                .padding(.bottom, 8)
                .safeAreaPadding(.bottom)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.smooth(duration: 0.28), value: isPlayerDocked)
        .sheet(isPresented: $model.isControlsPresented) {
            ReaderControlsView(model: model)
                .presentationDetents([.medium, .large])
        }
        .onAppear {
            spotify.bind(song: model.song)
            if !hasSeenReaderControlsTip {
                showsControlsTip = true
            }
        }
        .onDisappear {
            isTabBarHidden = false
            Task { await spotify.stopPlayback() }
        }
        .onChange(of: model.song?.id) { _, _ in
            spotify.bind(song: model.song)
        }
        .onChange(of: model.isControlsPresented) { _, presented in
            if presented { dismissControlsTip() }
        }
    }

    private func dismissControlsTip() {
        guard showsControlsTip || !hasSeenReaderControlsTip else { return }
        showsControlsTip = false
        hasSeenReaderControlsTip = true
    }

    /// Tapping an empty part of the cifra brings the bar back (and hides it again).
    private func toggleTabBar() {
        isTabBarHidden.toggle()
    }

    /// Right-edge swipe, the reverse of the system back gesture, opens reader controls.
    private var openControlsGesture: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .local)
            .onEnded { value in
                guard !model.isControlsPresented else { return }
                let movedLeft = value.translation.width < -44
                let mostlyHorizontal = abs(value.translation.width) > abs(value.translation.height)
                if movedLeft && mostlyHorizontal {
                    model.isControlsPresented = true
                }
            }
    }
}

private struct OpenURLSheet: View {
    @Bindable var model: AppViewModel
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("Link do Cifra Club") {
                    TextField("https://www.cifraclub.com.br/…", text: $model.openURLDraft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .focused($focused)
                }
            }
            .navigationTitle("Abrir cifra")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        model.isOpenURLPresented = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Abrir") {
                        Task { await model.submitOpenURLDraft() }
                    }
                    .disabled(model.openURLDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium])
    }
}

/// Keeps the left-edge swipe-back working after the navigation bar is hidden.
private struct ReaderPopGestureEnabler: UIViewControllerRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.coordinator = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: Controller, context: Context) {
        uiViewController.coordinator = context.coordinator
    }

    static func dismantleUIViewController(_ uiViewController: Controller, coordinator: Coordinator) {
        coordinator.restore(on: uiViewController.navigationController)
    }

    final class Controller: UIViewController {
        var coordinator: Coordinator?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            DispatchQueue.main.async { [weak self] in
                self?.coordinator?.install(on: self?.navigationController)
            }
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            coordinator?.restore(on: navigationController)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private weak var navigationController: UINavigationController?
        private weak var previousDelegate: UIGestureRecognizerDelegate?

        func install(on navigationController: UINavigationController?) {
            guard let navigationController else { return }
            let pop = navigationController.interactivePopGestureRecognizer
            if self.navigationController !== navigationController {
                previousDelegate = pop?.delegate
                self.navigationController = navigationController
            }
            pop?.isEnabled = true
            pop?.delegate = self
        }

        func restore(on navigationController: UINavigationController?) {
            let pop = navigationController?.interactivePopGestureRecognizer
            if pop?.delegate === self {
                pop?.delegate = previousDelegate
            }
            self.navigationController = nil
            previousDelegate = nil
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let navigationController else { return false }
            return navigationController.viewControllers.count > 1
        }
    }
}

/// Slides the real tab bar off the bottom edge, Dock-style, instead of the
/// system fade used by `.toolbar(.hidden, for: .tabBar)`.
private struct TabBarSlideEnabler: UIViewControllerRepresentable {
    let isHidden: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.coordinator = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: Controller, context: Context) {
        uiViewController.coordinator = context.coordinator
        context.coordinator.apply(isHidden: isHidden, from: uiViewController)
    }

    static func dismantleUIViewController(_ uiViewController: Controller, coordinator: Coordinator) {
        coordinator.restore()
    }

    final class Controller: UIViewController {
        var coordinator: Coordinator?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                coordinator?.apply(isHidden: coordinator?.desiredHidden ?? true, from: self, force: true)
            }
        }
    }

    final class Coordinator {
        var desiredHidden = true
        private var lastApplied: Bool?
        private weak var tabBar: UITabBar?

        func apply(isHidden: Bool, from controller: UIViewController, force: Bool = false) {
            desiredHidden = isHidden
            guard let found = controller.tabBarController?.tabBar else { return }
            tabBar = found
            guard force || lastApplied != isHidden else { return }
            lastApplied = isHidden

            let distance: CGFloat
            if let window = found.window {
                distance = window.bounds.height - found.frame.minY + 12
            } else {
                distance = found.bounds.height + 40
            }
            UIView.animate(
                withDuration: 0.38,
                delay: 0,
                options: [.curveEaseInOut, .allowUserInteraction]
            ) {
                found.transform = isHidden
                    ? CGAffineTransform(translationX: 0, y: max(distance, 0))
                    : .identity
            }
        }

        func restore() {
            tabBar?.transform = .identity
            lastApplied = false
        }
    }
}
