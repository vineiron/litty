import CoreGraphics
import Foundation
import LittyCore
import OSLog
import os

/// Dedicated-thread CGEventTap engine shared by Window Tiling (keyboard-only mask)
/// and Physical Clean Mode (full lock mask blocking keyboard, media keys, trackpad & mouse).
///
/// Key invariants:
/// - Runs on its own Thread + CFRunLoop so UI stalls never trip `.tapDisabledByTimeout`.
/// - Always passes unmodified events via `Unmanaged.passUnretained(event)` (zero leak).
/// - Always calls `CFMachPortInvalidate` on teardown (zero WindowServer mouse lag).
nonisolated final class InputTapEngine: @unchecked Sendable {
    enum Mode: Sendable, Equatable {
        case inactive
        case windowTiling
        case cleanMode
    }

    private struct ProtectedState: @unchecked Sendable {
        var mode: Mode = .inactive
        var isRunning: Bool = false
        var chordMachine = ArrowChordMachine()
        var unlockMachine = CleanModeUnlockMachine()
        var tap: CFMachPort?
        var runLoop: CFRunLoop?
        var onWindowAction: (@Sendable (WindowAction) -> Void)?
        var onTapFailed: (@Sendable () -> Void)?
    }

    private let logger = Logger(subsystem: "dev.litty.app", category: "input-tap")
    private let state = OSAllocatedUnfairLock(initialState: ProtectedState())
    private var thread: Thread?

    deinit {
        stop()
    }

    var isRunning: Bool {
        state.withLock { $0.isRunning }
    }

    var activeMode: Mode {
        state.withLock { $0.mode }
    }

    func setCallbacks(
        onWindowAction: @escaping @Sendable (WindowAction) -> Void,
        onTapFailed: (@Sendable () -> Void)? = nil
    ) {
        state.withLock { s in
            s.onWindowAction = onWindowAction
            s.onTapFailed = onTapFailed
        }
    }

    /// Reads current Clean Mode hold-to-unlock progress (`0.0 ... 1.0`).
    func cleanModeUnlockProgress(at timestamp: TimeInterval) -> Double {
        state.withLock { s in
            guard s.mode == .cleanMode else { return 0.0 }
            return s.unlockMachine.progress(at: timestamp)
        }
    }

    /// Starts the dedicated-thread CGEventTap for the requested mode.
    /// Returns false if Accessibility permission is missing or tap creation fails.
    @discardableResult
    func start(mode: Mode) -> Bool {
        guard mode != .inactive else {
            stop()
            return true
        }

        let alreadySameMode = state.withLock { s -> Bool in
            s.isRunning && s.mode == mode
        }
        if alreadySameMode { return true }

        stop()

        let readySemaphore = DispatchSemaphore(value: 0)
        let startedFlag = OSAllocatedUnfairLock(initialState: false)

        state.withLock { s in
            s.mode = mode
            s.isRunning = true
            s.chordMachine.reset()
            s.unlockMachine.reset()
        }

        let eventMask: CGEventMask = switch mode {
        case .inactive:
            0
        case .windowTiling:
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue)
        case .cleanMode:
            // Swallow all session events: keyboard, NSSystemDefined (14 / media & brightness keys),
            // mouse clicks/moves, scroll wheel, and trackpad gestures.
            ~CGEventMask(0)
        }

        let modeLabel = mode == .cleanMode ? "cleanMode" : "windowTiling"

        let worker = Thread { [self] in
            let callback: CGEventTapCallBack = { proxy, type, event, userInfo in
                guard let userInfo else {
                    return Unmanaged.passUnretained(event)
                }
                let engine = Unmanaged<InputTapEngine>.fromOpaque(userInfo).takeUnretainedValue()
                return engine.handleEvent(proxy: proxy, type: type, event: event)
            }

            guard let tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: eventMask,
                callback: callback,
                userInfo: Unmanaged.passUnretained(self).toOpaque()
            ) else {
                self.logger.error("Failed to create CGEventTap (Accessibility permission required)")
                self.state.withLock { s in
                    s.isRunning = false
                    s.mode = .inactive
                }
                readySemaphore.signal()
                return
            }

            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            let currentRL = CFRunLoopGetCurrent()

            self.state.withLockUnchecked { s in
                s.tap = tap
                s.runLoop = currentRL
            }

            CFRunLoopAddSource(currentRL, source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)

            startedFlag.withLock { $0 = true }
            readySemaphore.signal()
            self.logger.info("CGEventTap active on dedicated thread (mode: \(modeLabel))")

            while self.state.withLock({ $0.isRunning }) {
                let result = CFRunLoopRunInMode(.defaultMode, 0.25, true)
                if result == .stopped || result == .finished {
                    break
                }
            }

            CGEvent.tapEnable(tap: tap, enable: false)
            if let source {
                CFRunLoopRemoveSource(currentRL, source, .commonModes)
            }
            CFMachPortInvalidate(tap)

            self.state.withLockUnchecked { s in
                s.tap = nil
                s.runLoop = nil
            }
            self.logger.info("CGEventTap stopped and Mach port invalidated")
        }

        worker.name = "dev.litty.input-tap"
        worker.qualityOfService = .userInteractive
        self.thread = worker
        worker.start()

        _ = readySemaphore.wait(timeout: .now() + 2.0)
        return startedFlag.withLock { $0 }
    }

    func stop() {
        let (tapToDisable, rlToStop) = state.withLockUnchecked { s -> (CFMachPort?, CFRunLoop?) in
            guard s.isRunning || s.tap != nil else { return (nil, nil) }
            s.isRunning = false
            s.mode = .inactive
            s.chordMachine.reset()
            s.unlockMachine.reset()
            return (s.tap, s.runLoop)
        }

        if let tapToDisable {
            CGEvent.tapEnable(tap: tapToDisable, enable: false)
        }
        if let rlToStop {
            CFRunLoopStop(rlToStop)
        }
        thread = nil
    }

    // MARK: - Event Callback (Runs on Dedicated Tap Thread)

    private func handleEvent(
        proxy: CGEventTapProxy,
        type: CGEventType,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            logger.warning("CGEventTap disabled by system (\(type.rawValue)); attempting recovery")
            recoverTap()
            return Unmanaged.passUnretained(event)
        }

        let currentMode = state.withLock { $0.mode }
        if currentMode == .cleanMode {
            return handleCleanModeEvent(type: type, event: event)
        }

        return handleWindowTilingEvent(type: type, event: event)
    }

    private func handleCleanModeEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let modifiers = Self.extractModifiers(from: event.flags)
        let now = ProcessInfo.processInfo.systemUptime

        switch type {
        case .flagsChanged:
            state.withLock { s in
                s.unlockMachine.handleFlagsChanged(modifiers: modifiers)
            }
        case .keyDown:
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            state.withLock { s in
                s.unlockMachine.handleKeyDown(
                    keyCode: keyCode,
                    modifiers: modifiers,
                    isAutoRepeat: isRepeat,
                    timestamp: now
                )
            }
        case .keyUp:
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            state.withLock { s in
                s.unlockMachine.handleKeyUp(keyCode: keyCode)
            }
        default:
            break
        }

        // Swallow every keyboard, media/brightness (type 14), mouse, scroll & gesture event.
        return nil
    }

    private func handleWindowTilingEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let modifiers = Self.extractModifiers(from: event.flags)

        switch type {
        case .flagsChanged:
            state.withLock { s in
                s.chordMachine.handleFlagsChanged(modifiers: modifiers)
            }
            return Unmanaged.passUnretained(event)

        case .keyUp:
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            state.withLock { s in
                s.chordMachine.handleKeyUp(keyCode: keyCode)
            }
            return Unmanaged.passUnretained(event)

        case .keyDown:
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            let now = ProcessInfo.processInfo.systemUptime

            let (action, consumeRepeat, handler) = state.withLock {
                s -> (WindowAction?, Bool, (@Sendable (WindowAction) -> Void)?) in
                guard s.mode == .windowTiling else { return (nil, false, nil) }
                if isRepeat {
                    let shouldSwallow = s.chordMachine.shouldConsumeRepeat(
                        keyCode: keyCode,
                        modifiers: modifiers
                    )
                    return (nil, shouldSwallow, nil)
                }
                let resolved = s.chordMachine.handleKeyDown(
                    keyCode: keyCode,
                    modifiers: modifiers,
                    isAutoRepeat: false,
                    timestamp: now
                )
                return (resolved, false, s.onWindowAction)
            }

            if let action {
                handler?(action)
                return nil
            }
            if consumeRepeat {
                return nil
            }
            return Unmanaged.passUnretained(event)

        default:
            return Unmanaged.passUnretained(event)
        }
    }

    private func recoverTap() {
        let tap = state.withLockUnchecked { s -> CFMachPort? in
            s.isRunning ? s.tap : nil
        }
        guard let tap else { return }

        if CFMachPortIsValid(tap) {
            CGEvent.tapEnable(tap: tap, enable: true)
            logger.info("CGEventTap re-enabled after timeout")
        } else {
            let onFailed = state.withLock { s -> (@Sendable () -> Void)? in
                s.isRunning = false
                s.mode = .inactive
                return s.onTapFailed
            }
            logger.error("CGEventTap Mach port became invalid")
            onFailed?()
        }
    }

    /// Strips hardware noise flags (NumericPad / SecondaryFn set by arrow keys, CapsLock).
    private static func extractModifiers(from flags: CGEventFlags) -> KeyModifiers {
        var result: KeyModifiers = []
        if flags.contains(.maskControl) { result.insert(.control) }
        if flags.contains(.maskAlternate) { result.insert(.option) }
        if flags.contains(.maskShift) { result.insert(.shift) }
        if flags.contains(.maskCommand) { result.insert(.command) }
        return result
    }
}
