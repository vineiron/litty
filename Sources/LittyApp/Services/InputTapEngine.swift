import CoreGraphics
import Foundation
import LittyCore
import OSLog
import os

/// Dedicated-thread CGEventTap engine with strict per-session isolation and zero-freeze guarantees.
///
/// Safety invariants (non-negotiable):
/// 1. Each `start()` spawns an isolated `TapSession` owning its own Mach port & RunLoop.
///    An old thread can NEVER overwrite or orphan a newer session's tap.
/// 2. `stop()` immediately disables + invalidates the Mach port, stops the RunLoop,
///    and waits briefly for thread exit before returning.
/// 3. Clean Mode uses an EXPLICIT user-input mask only (never `~0` which traps internal macOS bits).
/// 4. Clean Mode enforces an independent hard deadline AND direct unlock check RIGHT ON THE TAP THREAD:
///    even if MainActor completely stalled, the tap thread itself disables & invalidates the tap!
/// 5. Unmodified events are always returned via `Unmanaged.passUnretained(event)`.
nonisolated final class InputTapEngine: @unchecked Sendable {
    enum Mode: Sendable, Equatable {
        case inactive
        case windowTiling
        case cleanMode(deadlineUptime: TimeInterval)
    }

    private struct EngineState {
        var activeSession: TapSession?
        var onWindowAction: (@Sendable (WindowAction) -> Void)?
        var onCleanModeUnlocked: (@Sendable () -> Void)?
        var onTapFailed: (@Sendable () -> Void)?
    }

    private let logger = Logger(subsystem: "dev.litty.app", category: "input-tap")
    private let state = OSAllocatedUnfairLock(initialState: EngineState())

    deinit {
        stop()
    }

    var isRunning: Bool {
        state.withLock { $0.activeSession?.isRunning ?? false }
    }

    func setCallbacks(
        onWindowAction: @escaping @Sendable (WindowAction) -> Void,
        onCleanModeUnlocked: (@Sendable () -> Void)? = nil,
        onTapFailed: (@Sendable () -> Void)? = nil
    ) {
        state.withLock { s in
            s.onWindowAction = onWindowAction
            s.onCleanModeUnlocked = onCleanModeUnlocked
            s.onTapFailed = onTapFailed
        }
    }

    func cleanModeUnlockProgress(at timestamp: TimeInterval) -> Double {
        let session = state.withLock { $0.activeSession }
        return session?.cleanModeUnlockProgress(at: timestamp) ?? 0.0
    }

    @discardableResult
    func start(mode: Mode) -> Bool {
        if case .inactive = mode {
            stop()
            return true
        }

        // Always fully stop and drain any previous session before creating a new one.
        stop()

        let callbacks = state.withLock { s in
            (s.onWindowAction, s.onCleanModeUnlocked, s.onTapFailed)
        }

        let session = TapSession(
            mode: mode,
            logger: logger,
            onWindowAction: callbacks.0,
            onCleanModeUnlocked: callbacks.1,
            onTapFailed: callbacks.2
        )

        let started = session.start()
        if started {
            state.withLock { $0.activeSession = session }
        }
        return started
    }

    func stop() {
        let existing = state.withLock { s -> TapSession? in
            let old = s.activeSession
            s.activeSession = nil
            return old
        }
        existing?.stopAndWait()
    }
}

// MARK: - Isolated Per-Session Tap Owner

private nonisolated final class TapSession: @unchecked Sendable {
    private struct SessionState: @unchecked Sendable {
        var isRunning: Bool = false
        var hasStopped: Bool = false
        var chordMachine = ArrowChordMachine()
        var unlockMachine = CleanModeUnlockMachine()
        var tap: CFMachPort?
        var runLoop: CFRunLoop?
    }

    private let mode: InputTapEngine.Mode
    private let logger: Logger
    private let onWindowAction: (@Sendable (WindowAction) -> Void)?
    private let onCleanModeUnlocked: (@Sendable () -> Void)?
    private let onTapFailed: (@Sendable () -> Void)?

    private let state = OSAllocatedUnfairLock(initialState: SessionState())
    private let exitSemaphore = DispatchSemaphore(value: 0)
    private var didStartThread = false

    init(
        mode: InputTapEngine.Mode,
        logger: Logger,
        onWindowAction: (@Sendable (WindowAction) -> Void)?,
        onCleanModeUnlocked: (@Sendable () -> Void)?,
        onTapFailed: (@Sendable () -> Void)?
    ) {
        self.mode = mode
        self.logger = logger
        self.onWindowAction = onWindowAction
        self.onCleanModeUnlocked = onCleanModeUnlocked
        self.onTapFailed = onTapFailed
    }

    var isRunning: Bool {
        state.withLock { $0.isRunning }
    }

    func cleanModeUnlockProgress(at timestamp: TimeInterval) -> Double {
        state.withLock { s in
            guard case .cleanMode = mode, s.isRunning else { return 0.0 }
            return s.unlockMachine.progress(at: timestamp)
        }
    }

    func start() -> Bool {
        let readySemaphore = DispatchSemaphore(value: 0)
        let startedFlag = OSAllocatedUnfairLock(initialState: false)

        let eventMask = Self.eventMask(for: mode)
        guard eventMask != 0 else { return false }

        state.withLock { s in
            s.isRunning = true
            s.hasStopped = false
        }

        didStartThread = true
        let worker = Thread { [self] in
            defer {
                self.exitSemaphore.signal()
            }

            let callback: CGEventTapCallBack = { proxy, type, event, userInfo in
                guard let userInfo else {
                    return Unmanaged.passUnretained(event)
                }
                let session = Unmanaged<TapSession>.fromOpaque(userInfo).takeUnretainedValue()
                return session.handleEvent(proxy: proxy, type: type, event: event)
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
                    s.hasStopped = true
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
            self.logger.info("TapSession started cleanly")

            while self.state.withLock({ $0.isRunning }) {
                // Independent tap-thread failsafe: if Clean Mode deadline expires OR Esc hold completes,
                // self-terminate RIGHT HERE without waiting for MainActor!
                if case let .cleanMode(deadline) = self.mode {
                    let now = ProcessInfo.processInfo.systemUptime
                    let unlocked = self.state.withLock { $0.unlockMachine.shouldUnlock(at: now) }
                    if now >= deadline || unlocked {
                        self.logger.notice("TapSession self-unlocking directly from tap thread")
                        self.state.withLock { $0.isRunning = false }
                        self.onCleanModeUnlocked?()
                        break
                    }
                }

                let result = CFRunLoopRunInMode(.defaultMode, 0.05, true)
                if result == .stopped || result == .finished {
                    break
                }
            }

            // Guaranteed deterministic cleanup of this session's own Mach port.
            CGEvent.tapEnable(tap: tap, enable: false)
            if let source {
                CFRunLoopRemoveSource(currentRL, source, .commonModes)
            }
            CFMachPortInvalidate(tap)

            self.state.withLockUnchecked { s in
                s.isRunning = false
                s.hasStopped = true
                s.tap = nil
                s.runLoop = nil
            }
            self.logger.info("TapSession stopped and Mach port invalidated")
        }

        worker.name = "dev.litty.input-tap-session"
        worker.qualityOfService = .userInteractive
        worker.start()

        _ = readySemaphore.wait(timeout: .now() + 2.0)
        return startedFlag.withLock { $0 }
    }

    func stopAndWait() {
        let (tap, rl) = state.withLockUnchecked { s -> (CFMachPort?, CFRunLoop?) in
            s.isRunning = false
            return (s.tap, s.runLoop)
        }

        // Immediately disable Mach port from caller thread so events pass through instantaneously.
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let rl {
            CFRunLoopStop(rl)
        }

        if didStartThread {
            // Wait briefly for the dedicated thread to invalidate its Mach port cleanly.
            _ = exitSemaphore.wait(timeout: .now() + 0.5)
        }
    }

    // MARK: - Tap Event Callback

    private func handleEvent(
        proxy: CGEventTapProxy,
        type: CGEventType,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            let stillActive = state.withLock { $0.isRunning }
            if stillActive {
                logger.warning("TapSession disabled by system (\(type.rawValue)); attempting recovery")
                recoverTap()
            }
            return Unmanaged.passUnretained(event)
        }

        // Never swallow anything if this session is already shutting down.
        guard state.withLock({ $0.isRunning }) else {
            return Unmanaged.passUnretained(event)
        }

        switch mode {
        case .inactive:
            return Unmanaged.passUnretained(event)
        case let .cleanMode(deadline):
            return handleCleanModeEvent(type: type, event: event, deadline: deadline)
        case .windowTiling:
            return handleWindowTilingEvent(type: type, event: event)
        }
    }

    private func handleCleanModeEvent(
        type: CGEventType,
        event: CGEvent,
        deadline: TimeInterval
    ) -> Unmanaged<CGEvent>? {
        let now = ProcessInfo.processInfo.systemUptime
        if now >= deadline {
            triggerDirectCleanUnlock()
            return Unmanaged.passUnretained(event)
        }

        let modifiers = Self.extractModifiers(from: event.flags)

        switch type {
        case .flagsChanged:
            state.withLock { $0.unlockMachine.handleFlagsChanged(modifiers: modifiers) }

        case .keyDown:
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0

            // Instant panic-escape hatch: Cmd + Opt + Ctrl + Esc unlocks immediately with zero delay.
            if keyCode == CleanModeUnlockMachine.escapeKeyCode &&
                modifiers == [.command, .option, .control]
            {
                triggerDirectCleanUnlock()
                return nil
            }

            let unlocked = state.withLock { s -> Bool in
                s.unlockMachine.handleKeyDown(
                    keyCode: keyCode,
                    modifiers: modifiers,
                    isAutoRepeat: isRepeat,
                    timestamp: now
                )
                return s.unlockMachine.shouldUnlock(at: now)
            }
            if unlocked {
                triggerDirectCleanUnlock()
                return nil
            }

        case .keyUp:
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            state.withLock { $0.unlockMachine.handleKeyUp(keyCode: keyCode) }

        default:
            break
        }

        return nil
    }

    private func triggerDirectCleanUnlock() {
        let (tap, rl) = state.withLockUnchecked { s -> (CFMachPort?, CFRunLoop?) in
            s.isRunning = false
            return (s.tap, s.runLoop)
        }
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let rl {
            CFRunLoopStop(rl)
        }
        onCleanModeUnlocked?()
    }

    private func handleWindowTilingEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let modifiers = Self.extractModifiers(from: event.flags)

        switch type {
        case .flagsChanged:
            state.withLock { $0.chordMachine.handleFlagsChanged(modifiers: modifiers) }
            return Unmanaged.passUnretained(event)

        case .keyUp:
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            state.withLock { $0.chordMachine.handleKeyUp(keyCode: keyCode) }
            return Unmanaged.passUnretained(event)

        case .keyDown:
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            let now = ProcessInfo.processInfo.systemUptime

            let (action, consumeRepeat) = state.withLock { s -> (WindowAction?, Bool) in
                if isRepeat {
                    let swallow = s.chordMachine.shouldConsumeRepeat(
                        keyCode: keyCode,
                        modifiers: modifiers
                    )
                    return (nil, swallow)
                }
                let resolved = s.chordMachine.handleKeyDown(
                    keyCode: keyCode,
                    modifiers: modifiers,
                    isAutoRepeat: false,
                    timestamp: now
                )
                return (resolved, false)
            }

            if let action {
                onWindowAction?(action)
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
            logger.info("TapSession re-enabled after timeout")
        } else {
            state.withLock { $0.isRunning = false }
            logger.error("TapSession Mach port became invalid")
            onTapFailed?()
        }
    }

    /// Explicit, strictly bounded event masks — NEVER uses `~0` (which traps internal macOS bits).
    private static func eventMask(for mode: InputTapEngine.Mode) -> CGEventMask {
        switch mode {
        case .inactive:
            return 0
        case .windowTiling:
            return (1 << CGEventType.keyDown.rawValue) |
                (1 << CGEventType.keyUp.rawValue) |
                (1 << CGEventType.flagsChanged.rawValue)
        case .cleanMode:
            // Explicit user input types only:
            // - Keyboard: keyDown, keyUp, flagsChanged
            // - Media / brightness keys: NSSystemDefined (rawValue 14)
            // - Mouse & trackpad buttons / drags / scroll wheel
            let sysDefinedBit: CGEventMask = 1 << 14
            return (1 << CGEventType.keyDown.rawValue) |
                (1 << CGEventType.keyUp.rawValue) |
                (1 << CGEventType.flagsChanged.rawValue) |
                sysDefinedBit |
                (1 << CGEventType.leftMouseDown.rawValue) |
                (1 << CGEventType.leftMouseUp.rawValue) |
                (1 << CGEventType.leftMouseDragged.rawValue) |
                (1 << CGEventType.rightMouseDown.rawValue) |
                (1 << CGEventType.rightMouseUp.rawValue) |
                (1 << CGEventType.rightMouseDragged.rawValue) |
                (1 << CGEventType.otherMouseDown.rawValue) |
                (1 << CGEventType.otherMouseUp.rawValue) |
                (1 << CGEventType.otherMouseDragged.rawValue) |
                (1 << CGEventType.scrollWheel.rawValue)
        }
    }

    private static func extractModifiers(from flags: CGEventFlags) -> KeyModifiers {
        var result: KeyModifiers = []
        if flags.contains(.maskControl) { result.insert(.control) }
        if flags.contains(.maskAlternate) { result.insert(.option) }
        if flags.contains(.maskShift) { result.insert(.shift) }
        if flags.contains(.maskCommand) { result.insert(.command) }
        return result
    }
}
