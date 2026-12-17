import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppViewModel
    @AppStorage(KeepDisplayAwake.storageKey) private var keepDisplayAwake = false
    @State private var backupText = ""

    var body: some View {
        ZStack {
            LibraryAtmosphere()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("Configurações")
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(.white)

                    settingsGroup("Exibição") {
                        settingsToggle("Ocultar diagramas", isOn: Binding(
                            get: { model.hideChordDiagrams },
                            set: { model.setHideChordDiagrams($0) }
                        ))
                        settingsDivider
                        settingsToggle("Ocultar cifra", isOn: Binding(
                            get: { model.hideChords },
                            set: { model.setHideChords($0) }
                        ))
                        settingsDivider
                        settingsToggle("Só acordes", isOn: Binding(
                            get: { model.contentMode == .chordsOnly },
                            set: { model.setChordsOnly($0) }
                        ))
                        settingsDivider
                        settingsToggle("Ocultar tablaturas", isOn: Binding(
                            get: { model.hideTablature },
                            set: { model.setHideTablature($0) }
                        ))
                        settingsDivider
                        settingsToggle("Acordes simplificados", isOn: Binding(
                            get: { model.simplifyChords },
                            set: { model.setSimplifyChords($0) }
                        ))
                    }

                    settingsGroup("Tela") {
                        settingsToggle("Manter tela ligada", isOn: $keepDisplayAwake)
                        Text("Impede que a tela hiberne enquanto o app estiver em primeiro plano.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 14)
                            .padding(.bottom, 12)
                    }

                    settingsGroup("Biblioteca") {
                        settingsButton("Colar link do Cifra Club") {
                            Task { await model.pasteAndOpen() }
                        }
                        settingsDivider
                        settingsButton("Abrir URL") {
                            model.isOpenURLPresented = true
                        }
                        settingsDivider
                        ShareLink(item: backupText) {
                            settingsRowLabel("Exportar backup", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.plain)
                        .disabled(backupText.isEmpty)
                    }

                    settingsGroup("Ajuda") {
                        Text("No Safari, use Compartilhar → Cifras para importar uma página do Cifra Club. Na cifra, o botão de controles (canto superior direito) abre tom, metrônomo e favoritos.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(14)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollContentBackground(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: backupIdentity) {
            backupText = model.libraryBackupText()
        }
    }

    /// Changes when the exported library actually changes, so toggles don't query SQLite.
    private var backupIdentity: String {
        let playlists = model.playlists
            .map { "\($0.id):\($0.songCount):\($0.updatedAt.timeIntervalSince1970)" }
            .joined(separator: ",")
        let favorites = model.favoriteSongs.map { String($0.id) }.joined(separator: ",")
        return playlists + "|" + favorites
    }

    private var settingsDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 1)
            .padding(.leading, 14)
    }

    private func settingsGroup<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            }
        }
    }

    private func settingsToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .font(.body)
            .foregroundStyle(.white)
            .tint(AppTheme.accent)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
    }

    private func settingsButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            settingsRowLabel(title, systemImage: nil)
        }
        .buttonStyle(.plain)
    }

    private func settingsRowLabel(_ title: String, systemImage: String?) -> some View {
        HStack(spacing: 10) {
            if let systemImage {
                Image(systemName: systemImage)
                    .foregroundStyle(AppTheme.accent)
                    .frame(width: 22)
            }
            Text(title)
                .font(.body)
                .foregroundStyle(.white)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}
