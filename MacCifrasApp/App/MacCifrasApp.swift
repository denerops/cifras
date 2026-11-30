import SwiftUI

@main
struct MacCifrasApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(KeepDisplayAwake.storageKey) private var keepDisplayAwake = false

    var body: some Scene {
        WindowGroup {
            ContentView()
                // Prefer the already-open window for maccifras:// (OAuth / deep links)
                // instead of spawning a second WindowGroup scene.
                .handlesExternalEvents(preferring: ["maccifras"], allowing: ["maccifras"])
                .onOpenURL { url in
                    NotificationCenter.default.post(name: .macCifrasOpenIncomingURL, object: url)
                }
        }
        // Empty set → never open a *new* scene just to handle external URLs.
        .handlesExternalEvents(matching: [])
        .defaultSize(width: 1100, height: 760)
        .commands {
            // Avoid ⌘N creating a second blank library window.
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .pasteboard) {
                Button("Copiar") {
                    NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil)
                }
                .keyboardShortcut("c", modifiers: .command)

                Button("Colar link da cifra") {
                    NotificationCenter.default.post(name: .macCifrasPasteAndOpen, object: nil)
                }
                .keyboardShortcut("v", modifiers: .command)

                Button("Selecionar Tudo") {
                    NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
                }
                .keyboardShortcut("a", modifiers: .command)
            }

            CommandMenu("Cifra") {
                Button("1 coluna") {
                    NotificationCenter.default.post(name: .macCifrasSetColumns, object: 1)
                }
                .keyboardShortcut("1", modifiers: [])

                Button("2 colunas") {
                    NotificationCenter.default.post(name: .macCifrasSetColumns, object: 2)
                }
                .keyboardShortcut("2", modifiers: [])

                Button("3 colunas") {
                    NotificationCenter.default.post(name: .macCifrasSetColumns, object: 3)
                }
                .keyboardShortcut("3", modifiers: [])

                Divider()

                Button("Aumentar tom") {
                    NotificationCenter.default.post(name: .macCifrasTransposeUp, object: nil)
                }
                .keyboardShortcut("+", modifiers: [])

                Button("Aumentar tom") {
                    NotificationCenter.default.post(name: .macCifrasTransposeUp, object: nil)
                }
                .keyboardShortcut("=", modifiers: [])

                Button("Diminuir tom") {
                    NotificationCenter.default.post(name: .macCifrasTransposeDown, object: nil)
                }
                .keyboardShortcut("-", modifiers: [])

                Button("Tom original") {
                    NotificationCenter.default.post(name: .macCifrasTransposeReset, object: nil)
                }
                .keyboardShortcut("0", modifiers: [])

                Divider()

                Button("Ocultar/mostrar diagramas") {
                    NotificationCenter.default.post(name: .macCifrasToggleChordDiagrams, object: nil)
                }

                Button("Ocultar/mostrar tablaturas") {
                    NotificationCenter.default.post(name: .macCifrasToggleTablature, object: nil)
                }
                // Tab is handled by AppDelegate's local key monitor — menu shortcuts can't bind Tab.
            }

            CommandMenu("Visualizar") {
                Button("Aumentar texto") {
                    NotificationCenter.default.post(name: .macCifrasIncreaseFont, object: nil)
                }
                .keyboardShortcut("=", modifiers: .command)

                Button("Aumentar texto") {
                    NotificationCenter.default.post(name: .macCifrasIncreaseFont, object: nil)
                }
                .keyboardShortcut("+", modifiers: [.command, .shift])

                Button("Diminuir texto") {
                    NotificationCenter.default.post(name: .macCifrasDecreaseFont, object: nil)
                }
                .keyboardShortcut("-", modifiers: .command)

                Divider()

                Button("Afinador…") {
                    NotificationCenter.default.post(name: .macCifrasShowTuner, object: nil)
                }
                .keyboardShortcut("t", modifiers: [])

                Button("Alternar barra lateral") {
                    NotificationCenter.default.post(name: .macCifrasToggleSidebar, object: nil)
                }
                .keyboardShortcut("m", modifiers: [])

                Divider()

                Toggle("Manter tela ligada", isOn: $keepDisplayAwake)
            }

            CommandGroup(after: .sidebar) {
                Button("Página inicial") {
                    NotificationCenter.default.post(name: .macCifrasGoHome, object: nil)
                }
                .keyboardShortcut("i", modifiers: .command)

                Button("Buscar…") {
                    NotificationCenter.default.post(name: .macCifrasOpenSearch, object: nil)
                }
                .keyboardShortcut(.space, modifiers: .option)

                Button("Abrir aba do Safari") {
                    NotificationCenter.default.post(name: .macCifrasOpenFromSafari, object: nil)
                }
                .keyboardShortcut("c", modifiers: [.command, .option])
            }

            CommandGroup(replacing: .help) {
                Button("Ajuda do Cifras…") {
                    NotificationCenter.default.post(name: .macCifrasShowHelp, object: nil)
                }
                .keyboardShortcut("h", modifiers: [])
            }
        }
    }
}
