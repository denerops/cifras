import SwiftUI
import UIKit

enum KeepDisplayAwake {
    static let storageKey = "keepDisplayAwake"
}

/// Disables the idle timer while the preference is on and the app is in the foreground.
enum DisplayWakeLock {
    @MainActor
    static func setEnabled(_ enabled: Bool) {
        UIApplication.shared.isIdleTimerDisabled = enabled
    }
}

struct KeepDisplayAwakeToolbarButton: View {
    @AppStorage(KeepDisplayAwake.storageKey) private var keepDisplayAwake = false

    var body: some View {
        Toggle(isOn: $keepDisplayAwake) {
            Image(systemName: "sun.max")
                .symbolVariant(keepDisplayAwake ? .fill : .none)
        }
        .toggleStyle(.button)
        .accessibilityLabel("Manter tela ligada")
        .accessibilityValue(keepDisplayAwake ? "Ativado" : "Desativado")
    }
}

struct KeepDisplayAwakeModifier: ViewModifier {
    @AppStorage(KeepDisplayAwake.storageKey) private var keepDisplayAwake = false
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onAppear(perform: sync)
            .onChange(of: keepDisplayAwake) { _, _ in sync() }
            .onChange(of: scenePhase) { _, _ in sync() }
            .onDisappear {
                DisplayWakeLock.setEnabled(false)
            }
    }

    private func sync() {
        DisplayWakeLock.setEnabled(keepDisplayAwake && scenePhase != .background)
    }
}

extension View {
    func keepDisplayAwake() -> some View {
        modifier(KeepDisplayAwakeModifier())
    }
}
