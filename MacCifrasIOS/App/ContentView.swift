import MacCifrasCore
import SwiftUI

struct ContentView: View {
    @Bindable var model: AppViewModel
    @State private var tuner = TunerEngine()

    var body: some View {
        NavigationStack(path: $model.path) {
            HomeView(model: model)
                .navigationDestination(for: LibraryRoute.self) { route in
                    switch route {
                    case .artist(let artist):
                        ArtistView(model: model, artist: artist)
                    case .reader:
                        ReaderScreen(model: model)
                    }
                }
        }
        .overlay {
            if model.isSearchPresented {
                SearchSheetView(model: model)
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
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
        .animation(.smooth(duration: 0.18), value: model.isSearchPresented)
        .animation(.smooth(duration: 0.15), value: model.isLoading)
        .onChange(of: model.path) { _, _ in
            model.syncReaderWithNavigationPath()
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
        .sheet(isPresented: $model.isTunerPresented) {
            TunerSheetView(engine: tuner)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .onChange(of: model.isTunerPresented) { _, presented in
            if presented {
                model.metronome.stop()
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

/// Pushed onto the main `NavigationStack` so the system edge-swipe back gesture works.
private struct ReaderScreen: View {
    @Bindable var model: AppViewModel

    var body: some View {
        ReaderView(model: model)
            .background(AppTheme.canvas.ignoresSafeArea())
            .navigationTitle(model.navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        model.isTunerPresented = true
                    } label: {
                        Image(systemName: "tuningfork")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Afinador")

                    Button {
                        model.isControlsPresented = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Controles")
                }
            }
            .sheet(isPresented: $model.isControlsPresented) {
                ReaderControlsView(model: model)
                    .presentationDetents([.medium, .large])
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
