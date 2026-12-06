import Carbon.HIToolbox
import Foundation
import SillyTrayCore

/// Registers a system-wide keyboard shortcut via Carbon `RegisterEventHotKey`
/// so macOS never prompts the user for Accessibility permissions.
@MainActor
final class GlobalHotKeyManager {
    private static let hotKeySignature: OSType = 0x5354_5259 // "STRY"
    private static let hotKeyID: UInt32 = 1

    var onHotKeyPressed: (@MainActor () -> Void)?

    nonisolated(unsafe) private var hotKeyRef: EventHotKeyRef?
    nonisolated(unsafe) private var eventHandlerRef: EventHandlerRef?

    init() {
        installEventHandler()
    }

    @discardableResult
    func register(_ shortcut: GlobalShortcut) -> Bool {
        unregister()
        guard shortcut.isValid else { return false }

        if eventHandlerRef == nil {
            installEventHandler()
        }

        let hotKeyID = EventHotKeyID(signature: Self.hotKeySignature, id: Self.hotKeyID)
        var newRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &newRef
        )

        guard status == noErr, let newRef else {
            return false
        }
        hotKeyRef = newRef
        return true
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }

    func stop() {
        unregister()
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        onHotKeyPressed = nil
    }

    private func installEventHandler() {
        guard eventHandlerRef == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let userData = Unmanaged.passUnretained(self).toOpaque()
        var handlerRef: EventHandlerRef?
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            Self.carbonEventCallback,
            1,
            &eventType,
            userData,
            &handlerRef
        )
        if status == noErr {
            eventHandlerRef = handlerRef
        }
    }

    private static let carbonEventCallback: EventHandlerUPP = { _, event, userData in
        guard let event, let userData else {
            return OSStatus(eventNotHandledErr)
        }

        var receivedID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &receivedID
        )
        guard status == noErr,
              receivedID.signature == GlobalHotKeyManager.hotKeySignature,
              receivedID.id == GlobalHotKeyManager.hotKeyID
        else {
            return OSStatus(eventNotHandledErr)
        }

        let manager = Unmanaged<GlobalHotKeyManager>.fromOpaque(userData).takeUnretainedValue()
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                manager.onHotKeyPressed?()
            }
        }
        return noErr
    }
}
