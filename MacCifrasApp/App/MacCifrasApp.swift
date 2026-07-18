import SwiftUI

@main
struct MacCifrasApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onOpenURL { url in
                    NotificationCenter.default.post(name: .macCifrasOpenIncomingURL, object: url)
                }
        }
        .defaultSize(width: 1100, height: 760)
        .commands {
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
            }

            CommandGroup(after: .sidebar) {
                Button("Alternar barra lateral") {
                    NotificationCenter.default.post(name: .macCifrasToggleSidebar, object: nil)
                }
                .keyboardShortcut("s", modifiers: [.command, .control])

                Button("Página inicial") {
                    NotificationCenter.default.post(name: .macCifrasGoHome, object: nil)
                }
                .keyboardShortcut("1", modifiers: [.command])

                Button("Buscar…") {
                    NotificationCenter.default.post(name: .macCifrasOpenSearch, object: nil)
                }
                .keyboardShortcut(.space, modifiers: .option)

                Button("Abrir aba do Safari") {
                    NotificationCenter.default.post(name: .macCifrasOpenFromSafari, object: nil)
                }
                .keyboardShortcut("c", modifiers: [.command, .option])
            }
        }
    }
}

extension Notification.Name {
    static let macCifrasPasteAndOpen = Notification.Name("macCifrasPasteAndOpen")
    static let macCifrasIncreaseFont = Notification.Name("macCifrasIncreaseFont")
    static let macCifrasDecreaseFont = Notification.Name("macCifrasDecreaseFont")
    static let macCifrasOpenSearch = Notification.Name("macCifrasOpenSearch")
    static let macCifrasGoHome = Notification.Name("macCifrasGoHome")
    static let macCifrasOpenFromSafari = Notification.Name("macCifrasOpenFromSafari")
    static let macCifrasOpenIncomingURL = Notification.Name("macCifrasOpenIncomingURL")
    static let macCifrasToggleSidebar = Notification.Name("macCifrasToggleSidebar")
}
