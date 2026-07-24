import SwiftUI

@main
struct MacCifrasIOSApp: App {
    @State private var model = AppViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .preferredColorScheme(.dark)
                .tint(AppTheme.accent)
                .onOpenURL { url in
                    Task { await model.openIncomingURL(url) }
                }
        }
    }
}
