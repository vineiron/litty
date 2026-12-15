import AppKit
import LittyCore
import OSLog

final class AppCoordinator: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "dev.litty.app", category: "lifecycle")
    private let telemetryReader = HardwareTelemetryReader()
    private let permissionManager = PermissionManager()
    private let inputTapEngine = InputTapEngine()
    private var windowTilingModule: WindowTilingModule?
    private var config = AppConfig.load()

    private var menuBarController: MenuBarController?
    private var settingsWindowController: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        logger.notice("Litty starting (M1 — Pure AppKit + Window Tiling)")

        let tiling = WindowTilingModule(
            inputTapEngine: inputTapEngine,
            permissionManager: permissionManager
        )
        self.windowTilingModule = tiling

        // Restore saved Window Tiling state silently (never prompt on launch).
        if config.windowTilingEnabled {
            _ = tiling.setEnabled(true, promptIfNeeded: false)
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
            onToggleWindowTiling: { [weak self] enabled in
                self?.handleToggleWindowTiling(enabled)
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
        windowTilingModule?.shutdown()
        menuBarController?.shutdown()
    }

    private func currentWindowTilingStatus() -> (enabledInConfig: Bool, isTapActive: Bool) {
        guard let tiling = windowTilingModule else { return (false, false) }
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
