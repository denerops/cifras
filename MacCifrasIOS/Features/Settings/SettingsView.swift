import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppViewModel
    @AppStorage(KeepDisplayAwake.storageKey) private var keepDisplayAwake = false

    var body: some View {
        Form {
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
                    get: { model.hideTablature },
                    set: { model.setHideTablature($0) }
                )) {
                    Text("Ocultar tablaturas")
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
            }
        }
        .navigationTitle("Configurações")
        .navigationBarTitleDisplayMode(.large)
    }
}
