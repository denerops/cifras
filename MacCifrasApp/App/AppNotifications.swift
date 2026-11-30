import SwiftUI

extension Notification.Name {
    static let macCifrasPasteAndOpen = Notification.Name("macCifrasPasteAndOpen")
    static let macCifrasIncreaseFont = Notification.Name("macCifrasIncreaseFont")
    static let macCifrasDecreaseFont = Notification.Name("macCifrasDecreaseFont")
    static let macCifrasOpenSearch = Notification.Name("macCifrasOpenSearch")
    static let macCifrasGoHome = Notification.Name("macCifrasGoHome")
    static let macCifrasOpenFromSafari = Notification.Name("macCifrasOpenFromSafari")
    static let macCifrasOpenIncomingURL = Notification.Name("macCifrasOpenIncomingURL")
    /// Cross-process forward when Launch Services starts a second instance for a URL.
    static let macCifrasForwardedOpenURL = Notification.Name("br.com.maccifras.forwardedOpenURL")
    static let macCifrasToggleSidebar = Notification.Name("macCifrasToggleSidebar")
    static let macCifrasSetColumns = Notification.Name("macCifrasSetColumns")
    static let macCifrasTransposeUp = Notification.Name("macCifrasTransposeUp")
    static let macCifrasTransposeDown = Notification.Name("macCifrasTransposeDown")
    static let macCifrasTransposeReset = Notification.Name("macCifrasTransposeReset")
    static let macCifrasToggleTablature = Notification.Name("macCifrasToggleTablature")
    static let macCifrasToggleChordDiagrams = Notification.Name("macCifrasToggleChordDiagrams")
    static let macCifrasShowHelp = Notification.Name("macCifrasShowHelp")
    static let macCifrasShowTuner = Notification.Name("macCifrasShowTuner")
}

/// Wires menu / global shortcut notifications into the main app model.
struct AppNotificationHandlers: ViewModifier {
    @Bindable var model: AppViewModel
    var spotify: SpotifyPlaybackModel
    var onToggleSidebar: () -> Void
    var onShowHelp: () -> Void
    var onShowTuner: () -> Void

    func body(content: Content) -> some View {
        content
            .modifier(LibraryNotificationHandlers(model: model, spotify: spotify))
            .modifier(
                ReaderNotificationHandlers(
                    model: model,
                    onToggleSidebar: onToggleSidebar,
                    onShowHelp: onShowHelp,
                    onShowTuner: onShowTuner
                )
            )
    }
}

private struct LibraryNotificationHandlers: ViewModifier {
    @Bindable var model: AppViewModel
    var spotify: SpotifyPlaybackModel

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .macCifrasPasteAndOpen)) { _ in
                Task { await model.pasteAndOpen() }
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
                Task {
                    if IncomingURLParser.isSpotifyCallback(url) {
                        await spotify.handleOAuthCallback(url)
                        return
                    }
                    await model.openIncomingURL(url)
                }
            }
    }
}

private struct ReaderNotificationHandlers: ViewModifier {
    @Bindable var model: AppViewModel
    var onToggleSidebar: () -> Void
    var onShowHelp: () -> Void
    var onShowTuner: () -> Void

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .macCifrasIncreaseFont)) { _ in
                model.increaseFont()
            }
            .onReceive(NotificationCenter.default.publisher(for: .macCifrasDecreaseFont)) { _ in
                model.decreaseFont()
            }
            .onReceive(NotificationCenter.default.publisher(for: .macCifrasToggleSidebar)) { _ in
                onToggleSidebar()
            }
            .onReceive(NotificationCenter.default.publisher(for: .macCifrasSetColumns)) { notification in
                guard let count = notification.object as? Int else { return }
                model.setColumnCount(count)
            }
            .onReceive(NotificationCenter.default.publisher(for: .macCifrasTransposeUp)) { _ in
                model.transpose(1)
            }
            .onReceive(NotificationCenter.default.publisher(for: .macCifrasTransposeDown)) { _ in
                model.transpose(-1)
            }
            .onReceive(NotificationCenter.default.publisher(for: .macCifrasTransposeReset)) { _ in
                model.resetTranspose()
            }
            .onReceive(NotificationCenter.default.publisher(for: .macCifrasToggleTablature)) { _ in
                model.setHideTablature(!model.hideTablature)
            }
            .onReceive(NotificationCenter.default.publisher(for: .macCifrasToggleChordDiagrams)) { _ in
                model.setHideChordDiagrams(!model.hideChordDiagrams)
            }
            .onReceive(NotificationCenter.default.publisher(for: .macCifrasShowHelp)) { _ in
                onShowHelp()
            }
            .onReceive(NotificationCenter.default.publisher(for: .macCifrasShowTuner)) { _ in
                onShowTuner()
            }
    }
}
