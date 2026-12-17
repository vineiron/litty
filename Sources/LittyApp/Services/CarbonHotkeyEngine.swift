import Carbon.HIToolbox
import Foundation
import OSLog

final class CarbonHotkeyEngine {
    enum HotkeyID: UInt32, CaseIterable, Hashable {
        case captureFullscreen = 1
        case captureArea = 2
        case captureOCR = 3
    }

    private static let signature: OSType = 0x4C54_5459

    private let logger = Logger(subsystem: "dev.litty.app", category: "carbon-hotkey")
    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var callbacks: [UInt32: () -> Void] = [:]
    private(set) var failedRegistrations: Set<HotkeyID> = []

    init() {
        installHandlerIfNeeded()
    }

    deinit {
    }

    @discardableResult
    func register(
        id: HotkeyID,
        keyCode: UInt32,
        carbonModifiers: UInt32,
        handler: @escaping () -> Void
    ) -> Bool {
        installHandlerIfNeeded()
        unregister(id: id)

        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id.rawValue)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode,
            carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )

        if status == noErr, let ref {
            hotKeyRefs[id.rawValue] = ref
            callbacks[id.rawValue] = handler
            failedRegistrations.remove(id)
            logger.info("Registered Carbon hotkey id=\(id.rawValue) keyCode=\(keyCode)")
            return true
        } else {
            failedRegistrations.insert(id)
            logger.error("Failed to register Carbon hotkey id=\(id.rawValue) status=\(status)")
            return false
        }
    }

    func unregister(id: HotkeyID) {
        if let ref = hotKeyRefs.removeValue(forKey: id.rawValue) {
            UnregisterEventHotKey(ref)
        }
        callbacks.removeValue(forKey: id.rawValue)
        failedRegistrations.remove(id)
    }

    func unregisterAll(removeHandler: Bool = false) {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        callbacks.removeAll()
        failedRegistrations.removeAll()

        if removeHandler, let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }

    private func installHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, eventRef, userData in
            guard let eventRef, let userData else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                eventRef,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr, hotKeyID.signature == CarbonHotkeyEngine.signature else {
                return OSStatus(eventNotHandledErr)
            }

            let engine = Unmanaged<CarbonHotkeyEngine>.fromOpaque(userData).takeUnretainedValue()
            let id = hotKeyID.id
            MainActor.assumeIsolated {
                engine.dispatch(id: id)
            }
            return noErr
        }

        var handlerRef: EventHandlerRef?
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &handlerRef
        )

        if status == noErr {
            eventHandlerRef = handlerRef
        } else {
            logger.error("Failed to install Carbon event handler: \(status)")
        }
    }

    private func dispatch(id: UInt32) {
        callbacks[id]?()
    }
}
