import AppKit
import Carbon

/// System-wide hotkey (works even when Safari is focused).
final class GlobalHotKey: @unchecked Sendable {
    static let shared = GlobalHotKey()

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var callback: (@Sendable () -> Void)?
    private let lock = NSLock()

    private init() {}

    /// Registers ⌥⌘C by default (Option + Command + C).
    func register(
        keyCode: UInt32 = UInt32(kVK_ANSI_C),
        modifiers: UInt32 = UInt32(optionKey | cmdKey),
        handler: @escaping @Sendable () -> Void
    ) {
        lock.lock()
        defer { lock.unlock() }

        unregisterLocked()
        callback = handler

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, _, userData) -> OSStatus in
                guard let userData else { return OSStatus(eventNotHandledErr) }
                let hotKey = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async {
                    hotKey.callback?()
                }
                return noErr
            },
            1,
            &eventType,
            userData,
            &handlerRef
        )

        guard status == noErr else { return }

        let hotKeyID = EventHotKeyID(
            signature: OSType(0x4D434946), // 'MCIF'
            id: 1
        )

        RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    func unregister() {
        lock.lock()
        defer { lock.unlock() }
        unregisterLocked()
    }

    private func unregisterLocked() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let handlerRef {
            RemoveEventHandler(handlerRef)
            self.handlerRef = nil
        }
        callback = nil
    }

    deinit {
        unregisterLocked()
    }
}
