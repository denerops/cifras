import AppKit
import SwiftUI

enum KeepDisplayAwake {
    static let storageKey = "keepDisplayAwake"
}

/// Prevents idle display sleep while the preference is on and the app is frontmost.
enum DisplayWakeLock {
    @MainActor
    private static var activity: NSObjectProtocol?

    @MainActor
    static func setEnabled(_ enabled: Bool) {
        if enabled {
            guard activity == nil else { return }
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiated, .idleDisplaySleepDisabled],
                reason: "Manter a tela ligada enquanto o Mac Cifras está em primeiro plano"
            )
        } else if let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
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
        .help(
            keepDisplayAwake
                ? "Tela sempre ligada. Clique para permitir hibernação."
                : "Manter a tela ligada enquanto o app estiver em primeiro plano."
        )
        .accessibilityLabel("Manter tela ligada")
        .accessibilityValue(keepDisplayAwake ? "Ativado" : "Desativado")
    }
}

struct KeepDisplayAwakeModifier: ViewModifier {
    @AppStorage(KeepDisplayAwake.storageKey) private var keepDisplayAwake = false
    @State private var isAppActive = NSApp.isActive

    func body(content: Content) -> some View {
        content
            .onAppear(perform: sync)
            .onChange(of: keepDisplayAwake) { _, _ in sync() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                isAppActive = true
                sync()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
                isAppActive = false
                sync()
            }
            .onDisappear {
                DisplayWakeLock.setEnabled(false)
            }
    }

    private func sync() {
        DisplayWakeLock.setEnabled(keepDisplayAwake && isAppActive)
    }
}

extension View {
    func keepDisplayAwake() -> some View {
        modifier(KeepDisplayAwakeModifier())
    }
}
