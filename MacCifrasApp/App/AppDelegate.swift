import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Tab is reserved for focus navigation, so menu `.keyboardShortcut(.tab)` never fires.
    private var tabKeyMonitor: Any?
    private var forwardedURLObserver: NSObjectProtocol?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Primary instance listens for URLs forwarded by a short-lived secondary process.
        forwardedURLObserver = DistributedNotificationCenter.default().addObserver(
            forName: .macCifrasForwardedOpenURL,
            object: nil,
            queue: .main
        ) { notification in
            guard let raw = notification.object as? String,
                  let url = URL(string: raw)
            else { return }
            Task { @MainActor in
                NSApp.activate()
                NotificationCenter.default.post(name: .macCifrasOpenIncomingURL, object: url)
            }
        }
    }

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
        MainActor.assumeIsolated {
            DisplayWakeLock.setEnabled(false)
        }
        GlobalHotKey.shared.unregister()
        if let tabKeyMonitor {
            NSEvent.removeMonitor(tabKeyMonitor)
        }
        if let forwardedURLObserver {
            DistributedNotificationCenter.default().removeObserver(forwardedURLObserver)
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
        // If Launch Services started a second process for the URL, hand it off and quit.
        if let primary = Self.olderInstance() {
            for url in urls {
                DistributedNotificationCenter.default().postNotificationName(
                    .macCifrasForwardedOpenURL,
                    object: url.absoluteString,
                    userInfo: nil,
                    deliverImmediately: true
                )
            }
            primary.activate(options: [.activateAllWindows])
            DispatchQueue.main.async {
                NSApp.terminate(nil)
            }
            return
        }

        NSApp.activate()
        for url in urls {
            NotificationCenter.default.post(name: .macCifrasOpenIncomingURL, object: url)
        }
    }

    /// Another running copy of this app that launched before us (the “real” instance).
    private static func olderInstance() -> NSRunningApplication? {
        guard let bundleID = Bundle.main.bundleIdentifier else { return nil }
        let myPID = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != myPID }
        return others.min { a, b in
            (a.launchDate ?? .distantFuture) < (b.launchDate ?? .distantFuture)
        }
    }
}
