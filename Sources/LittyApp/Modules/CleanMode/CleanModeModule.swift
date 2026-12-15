import AppKit
import Foundation
import OSLog

/// Coordinates Physical Clean Mode:
/// - Full keyboard + media-key (`CGEventType(14)`) + trackpad/mouse lock via `InputTapEngine`
/// - Per-screen pure-black dust overlay with 2-second hold-to-unlock progress ring
/// - Hard failsafe auto-unlock timeout + balanced cursor hide/unhide + Window Tiling restoration
final class CleanModeModule {
    enum ActivationResult: Equatable {
        case active
        case missingAccessibilityPermission
        case tapCreationFailed
    }

    private let logger = Logger(subsystem: "dev.litty.app", category: "clean-mode")
    private let inputTapEngine: InputTapEngine
    private let permissionManager: PermissionManager
    private let restorePreviousTapMode: () -> Void

    private var overlayWindows: [CleanOverlayWindow] = []
    private var hudTimer: Timer?
    private var failsafeDeadline: TimeInterval = 0
    private var cursorHidden: Bool = false

    private(set) var isActive: Bool = false

    init(
        inputTapEngine: InputTapEngine,
        permissionManager: PermissionManager,
        restorePreviousTapMode: @escaping () -> Void
    ) {
        self.inputTapEngine = inputTapEngine
        self.permissionManager = permissionManager
        self.restorePreviousTapMode = restorePreviousTapMode
    }

    @discardableResult
    func activate(timeoutSeconds: TimeInterval = 300.0) -> ActivationResult {
        guard !isActive else { return .active }

        guard permissionManager.isAccessibilityGranted else {
            permissionManager.requestAccessibilityPrompt()
            permissionManager.openAccessibilitySettings()
            logger.notice("Clean Mode requires Accessibility permission")
            return .missingAccessibilityPermission
        }

        let clampedTimeout = max(30.0, timeoutSeconds)
        let deadline = ProcessInfo.processInfo.systemUptime + clampedTimeout

        // Present overlays BEFORE engaging input lock so AppKit window focus settles cleanly.
        showOverlays()

        guard inputTapEngine.start(mode: .cleanMode(deadlineUptime: deadline)) else {
            logger.error("Failed to start Clean Mode CGEventTap")
            dismissOverlays()
            restorePreviousTapMode()
            return .tapCreationFailed
        }

        isActive = true
        failsafeDeadline = deadline

        hideCursorSafely()
        startHUDTimer()

        logger.notice("Physical Clean Mode active (auto-unlock failsafe: \(Int(clampedTimeout))s)")
        return .active
    }

    func deactivate() {
        guard isActive || !overlayWindows.isEmpty || cursorHidden else { return }

        hudTimer?.invalidate()
        hudTimer = nil

        dismissOverlays()
        unhideCursorSafely()

        isActive = false
        inputTapEngine.stop()
        restorePreviousTapMode()

        logger.notice("Physical Clean Mode unlocked and input restored")
    }

    func shutdown() {
        if isActive || !overlayWindows.isEmpty || cursorHidden {
            hudTimer?.invalidate()
            hudTimer = nil
            dismissOverlays()
            unhideCursorSafely()
            isActive = false
            inputTapEngine.stop()
        }
    }

    private func dismissOverlays() {
        for window in overlayWindows {
            window.orderOut(nil)
            window.close()
        }
        overlayWindows.removeAll()
    }

    // MARK: - Overlays & Polling

    private func showOverlays() {
        let screens = NSScreen.screens
        let primaryScreen = NSScreen.main ?? screens.first

        for screen in screens {
            let isPrimary = (screen == primaryScreen)
            let overlay = CleanOverlayWindow(screen: screen, showHUD: isPrimary)
            overlay.orderFrontRegardless()
            if isPrimary {
                overlay.makeKeyAndOrderFront(nil)
            }
            overlayWindows.append(overlay)
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    private func startHUDTimer() {
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tickHUD()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        hudTimer = timer
        tickHUD()
    }

    private func tickHUD() {
        guard isActive else { return }
        let now = ProcessInfo.processInfo.systemUptime

        // Failsafe auto-unlock timeout guarantees user can never get locked out.
        if now >= failsafeDeadline {
            logger.notice("Clean Mode auto-unlocked via failsafe timer")
            deactivate()
            return
        }

        let progress = inputTapEngine.cleanModeUnlockProgress(at: now)
        if progress >= 1.0 {
            deactivate()
            return
        }

        let remaining = Int(ceil(failsafeDeadline - now))
        for window in overlayWindows {
            window.update(unlockProgress: progress, remainingSeconds: remaining)
        }
    }

    private func hideCursorSafely() {
        guard !cursorHidden else { return }
        NSCursor.hide()
        cursorHidden = true
    }

    private func unhideCursorSafely() {
        guard cursorHidden else { return }
        NSCursor.unhide()
        cursorHidden = false
    }
}
