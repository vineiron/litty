import AppKit
import Foundation
import OSLog

/// Coordinates Physical Clean Mode:
/// - Full keyboard + media-key (`CGEventType(14)`) + trackpad/mouse lock via `InputTapEngine`
/// - Per-screen pure-black dust overlay with centered I-1 hold-to-unlock gauge ring
/// - Unlocks on deliberate Hold `Esc` (2.5s), backed by a silent 5-minute safety auto-unlock failsafe
final class CleanModeModule {
    static let silentFailsafeSeconds: TimeInterval = 300.0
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
    func activate() -> ActivationResult {
        guard !isActive else { return .active }

        guard permissionManager.isAccessibilityGranted else {
            permissionManager.requestAccessibilityPrompt()
            permissionManager.openAccessibilitySettings()
            logger.notice("Clean Mode requires Accessibility permission")
            return .missingAccessibilityPermission
        }

        // Present overlays BEFORE engaging input lock so AppKit window focus settles cleanly.
        showOverlays()

        guard inputTapEngine.start(mode: .cleanMode(maxDurationSeconds: Self.silentFailsafeSeconds)) else {
            logger.error("Failed to start Clean Mode CGEventTap")
            dismissOverlays()
            restorePreviousTapMode()
            return .tapCreationFailed
        }

        isActive = true
        hideCursorSafely()
        startHUDTimer()

        logger.notice("Physical Clean Mode active (Hold Esc 2.5s to unlock)")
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
        NSApp.activate()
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
        let progress = inputTapEngine.cleanModeUnlockProgress(at: now)
        if progress >= 1.0 {
            deactivate()
            return
        }

        for window in overlayWindows {
            window.update(unlockProgress: progress)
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
