import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppViewModel
    @AppStorage(KeepDisplayAwake.storageKey) private var keepDisplayAwake = false

    var body: some View {
        Form {
            Section {
                Text("Configurações")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
            }

            Section("Exibição") {
                Toggle(isOn: Binding(
                    get: { model.hideChordDiagrams },
                    set: { model.setHideChordDiagrams($0) }
                )) {
                    Text("Ocultar diagramas")
                }
                Toggle(isOn: Binding(
                    get: { model.hideChords },
                    set: { model.setHideChords($0) }
                )) {
                    Text("Ocultar cifra")
                }
                Toggle(isOn: Binding(
                    get: { model.contentMode == .chordsOnly },
                    set: { model.setChordsOnly($0) }
                )) {
                    Text("Só acordes")
                }
                Toggle(isOn: Binding(
                    get: { model.hideTablature },
                    set: { model.setHideTablature($0) }
                )) {
                    Text("Ocultar tablaturas")
                }
                Toggle(isOn: Binding(
                    get: { model.simplifyChords },
                    set: { model.setSimplifyChords($0) }
                )) {
                    Text("Acordes simplificados")
                }
            }

            Section {
                Toggle("Manter tela ligada", isOn: $keepDisplayAwake)
            } footer: {
                Text("Impede que a tela hiberne enquanto o app estiver em primeiro plano.")
            }

            Section("Biblioteca") {
                Button("Colar link do Cifra Club") {
                    Task { await model.pasteAndOpen() }
                }
                Button("Abrir URL") {
                    model.isOpenURLPresented = true
                }
                ShareLink(item: model.libraryBackupText()) {
                    Label("Exportar backup", systemImage: "square.and.arrow.up")
                }
            }

            Section("Ajuda") {
                Text("No Safari, use Compartilhar → Cifras para importar uma página do Cifra Club. Na cifra, o botão de controles (canto superior direito) abre tom, metrônomo e favoritos.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(LibraryAtmosphere())
        .toolbar(.hidden, for: .navigationBar)
    }
}
