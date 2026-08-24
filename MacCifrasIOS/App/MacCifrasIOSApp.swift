import SwiftUI

@main
struct MacCifrasIOSApp: App {
    @State private var model = AppViewModel()
    @State private var spotify = SpotifyPlaybackModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model, spotify: spotify)
                .preferredColorScheme(.dark)
                .tint(AppTheme.accent)
                .keepDisplayAwake()
                .onOpenURL { url in
                    if IncomingURLParser.isSpotifyCallback(url) {
                        Task { await spotify.handleOAuthCallback(url) }
                    } else {
                        Task { await model.openIncomingURL(url) }
                    }
                }
        }
    }
}
