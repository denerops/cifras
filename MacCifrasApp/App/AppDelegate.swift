import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Tab is reserved for focus navigation, so menu `.keyboardShortcut(.tab)` never fires.
    private var tabKeyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Bare SPM executables often launch without becoming a regular app,
        // so TextFields never receive key/paste events.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { notification in
            guard let window = notification.object as? NSWindow else { return }
            MainActor.assumeIsolated {
                Self.configureTitleBar(window)
            }
        }
        NSApp.windows.forEach(Self.configureTitleBar)

        // ⌥⌘C — grab current Safari Cifra Club tab and open it here.
        GlobalHotKey.shared.register {
            NotificationCenter.default.post(name: .macCifrasOpenFromSafari, object: nil)
        }

        // Local monitors run on the main thread; Tab can't be bound via menu shortcuts.
        tabKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // kVK_Tab
            guard event.keyCode == 48 else { return event }
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard mods.isEmpty else { return event }

            let editing = MainActor.assumeIsolated { Self.isEditingText }
            if editing { return event }

            NotificationCenter.default.post(name: .macCifrasToggleTablature, object: nil)
            return nil
        }
    }

    @MainActor
    private static var isEditingText: Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        if responder is NSTextView || responder is NSTextField {
            return true
        }
        // Field editor / SwiftUI text input often sits behind the window's field editor.
        if let view = responder as? NSView, view is NSText {
            return true
        }
        return false
    }

    @MainActor
    private static func configureTitleBar(_ window: NSWindow) {
        // Let the window ambient show through the title bar (no solid chrome fill).
        window.titlebarAppearsTransparent = true
        // Custom principal title is centered; hide the system title label.
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = NSColor(calibratedRed: 0.02, green: 0.02, blue: 0.02, alpha: 1)
    }

    func applicationWillTerminate(_ notification: Notification) {
        GlobalHotKey.shared.unregister()
        if let tabKeyMonitor {
            NSEvent.removeMonitor(tabKeyMonitor)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            // Clicking the Dock icon with no windows should not spawn a second app —
            // SwiftUI WindowGroup recreates the scene when activated.
            NSApp.activate(ignoringOtherApps: true)
        }
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            NotificationCenter.default.post(name: .macCifrasOpenIncomingURL, object: url)
        }
    }
}
