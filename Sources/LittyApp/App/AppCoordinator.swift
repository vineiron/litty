import AppKit
import LittyCore
import OSLog

final class AppCoordinator: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "dev.litty.app", category: "lifecycle")
    private let telemetryReader = HardwareTelemetryReader()
    private let permissionManager = PermissionManager()
    private let inputTapEngine = InputTapEngine()
    private var windowTilingModule: WindowTilingModule?
    private var cleanModeModule: CleanModeModule?
    private var screenshotModule: ScreenshotModule?
    private var config = AppConfig.load()

    private var menuBarController: MenuBarController?
    private var settingsWindowController: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        logger.notice("Litty starting (M3 — Pure AppKit + Tiling + Clean Mode + Screenshot)")

        let tiling = WindowTilingModule(
            inputTapEngine: inputTapEngine,
            permissionManager: permissionManager,
            onCleanModeUnlocked: { [weak self] in
                self?.cleanModeModule?.deactivate()
            }
        )
        self.windowTilingModule = tiling

        let cleanMode = CleanModeModule(
            inputTapEngine: inputTapEngine,
            permissionManager: permissionManager,
            restorePreviousTapMode: { [weak self] in
                guard let self else { return }
                if self.config.windowTilingEnabled {
                    _ = self.windowTilingModule?.setEnabled(true, promptIfNeeded: false)
                }
            }
        )
        self.cleanModeModule = cleanMode

        let screenshot = ScreenshotModule(permissionManager: permissionManager)
        self.screenshotModule = screenshot

        // Restore saved modules silently (never prompt on launch).
        if config.windowTilingEnabled {
            _ = tiling.setEnabled(true, promptIfNeeded: false)
        }
        if config.screenshotEnabled {
            screenshot.setHotkeysEnabled(true)
        }

        let menuBar = MenuBarController(
            config: config,
            readTelemetry: { [weak self] in
                self?.telemetryReader.readSnapshot()
            },
            readPermissions: { [weak self] in
                self?.permissionManager.currentSnapshot()
            },
            readWindowTilingState: { [weak self] in
                self?.currentWindowTilingStatus() ?? (false, false)
            },
            readScreenshotEnabled: { [weak self] in
                self?.config.screenshotEnabled ?? false
            },
            onToggleWindowTiling: { [weak self] enabled in
                self?.handleToggleWindowTiling(enabled)
            },
            onToggleScreenshotHotkeys: { [weak self] enabled in
                self?.handleToggleScreenshotHotkeys(enabled)
            },
            onCaptureScreenshot: { [weak self] kind in
                self?.handleCaptureScreenshot(kind)
            },
            onStartCleanMode: { [weak self] in
                self?.handleStartCleanMode()
            },
            onOpenAccessibilitySettings: { [weak self] in
                self?.permissionManager.openAccessibilitySettings()
            },
            onOpenSettings: { [weak self] in
                self?.showSettings()
            },
            onQuit: {
                NSApplication.shared.terminate(nil)
            }
        )
        self.menuBarController = menuBar
    }

    func applicationWillTerminate(_ notification: Notification) {
        logger.notice("Litty terminating cleanly")
        cleanModeModule?.shutdown()
        screenshotModule?.shutdown()
        windowTilingModule?.shutdown()
        menuBarController?.shutdown()
    }

    private func currentWindowTilingStatus() -> (enabledInConfig: Bool, isTapActive: Bool) {
        guard let tiling = windowTilingModule else { return (false, false) }
        if cleanModeModule?.isActive == true {
            return (config.windowTilingEnabled, tiling.isActive)
        }
        // If the user previously turned it ON and just granted Accessibility in System Settings,
        // auto-activate cleanly without requiring an app restart!
        if config.windowTilingEnabled && !tiling.isActive && permissionManager.isAccessibilityGranted {
            _ = tiling.setEnabled(true, promptIfNeeded: false)
        }
        return (config.windowTilingEnabled, tiling.isActive)
    }

    private func handleToggleWindowTiling(_ enabled: Bool) {
        config.windowTilingEnabled = enabled
        config.save()

        let result = windowTilingModule?.setEnabled(enabled, promptIfNeeded: enabled)
        if result == .missingAccessibilityPermission {
            permissionManager.openAccessibilitySettings()
        }
        menuBarController?.applyConfig(config)
    }

    private func handleToggleScreenshotHotkeys(_ enabled: Bool) {
        config.screenshotEnabled = enabled
        config.save()
        screenshotModule?.setHotkeysEnabled(enabled)
        menuBarController?.applyConfig(config)
    }

    private func handleCaptureScreenshot(_ kind: ScreenshotModule.CaptureKind) {
        menuBarController?.closePopover()
        screenshotModule?.triggerCapture(kind, delayMilliseconds: 140)
    }

    private func handleStartCleanMode() {
        menuBarController?.closePopover()
        _ = cleanModeModule?.activate()
    }

    private func showSettings() {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(
                config: config,
                permissionManager: permissionManager,
                onConfigChanged: { [weak self] updated in
                    guard let self else { return }
                    self.config = updated
                    updated.save()
                    self.menuBarController?.applyConfig(updated)
                }
            )
        }
        settingsWindowController?.showAndRefresh()
    }
}
