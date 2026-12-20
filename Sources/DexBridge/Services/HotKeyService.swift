import Carbon
import Foundation

@MainActor
final class HotKeyService {
    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var eventHandlerRef: EventHandlerRef?
    private var callbacks: [UInt32: @MainActor () -> Void] = [:]

    func registerDefaultHotKeys(
        onToggleDeX: @escaping @MainActor () -> Void,
        onSnapScreenshot: @escaping @MainActor () -> Void,
        onTogglePrivacyShield: @escaping @MainActor () -> Void,
        onLockAndVanish: @escaping @MainActor () -> Void
    ) {
        unregisterAll()

        callbacks[1] = onToggleDeX
        callbacks[2] = onSnapScreenshot
        callbacks[3] = onTogglePrivacyShield
        callbacks[4] = onLockAndVanish

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let userData, let event else { return noErr }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr else { return noErr }
                let service = Unmanaged<HotKeyService>.fromOpaque(userData).takeUnretainedValue()
                let id = hotKeyID.id
                Task { @MainActor in
                    service.callbacks[id]?()
                }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &eventHandlerRef
        )

        let modifiers = UInt32(cmdKey | shiftKey)
        // Cmd+Shift+D (kVK_ANSI_D = 0x02)
        register(id: 1, keyCode: UInt32(kVK_ANSI_D), modifiers: modifiers)
        // Cmd+Shift+S (kVK_ANSI_S = 0x01)
        register(id: 2, keyCode: UInt32(kVK_ANSI_S), modifiers: modifiers)
        // Cmd+Shift+P (kVK_ANSI_P = 0x23)
        register(id: 3, keyCode: UInt32(kVK_ANSI_P), modifiers: modifiers)
        // Cmd+Shift+L (kVK_ANSI_L = 0x25)
        register(id: 4, keyCode: UInt32(kVK_ANSI_L), modifiers: modifiers)
    }

    func unregisterAll() {
        for ref in hotKeyRefs {
            if let ref {
                UnregisterEventHotKey(ref)
            }
        }
        hotKeyRefs.removeAll()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
        callbacks.removeAll()
    }

    private func register(id: UInt32, keyCode: UInt32, modifiers: UInt32) {
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x44455842), id: id) // 'DEXB'
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr {
            hotKeyRefs.append(ref)
        }
    }
}
