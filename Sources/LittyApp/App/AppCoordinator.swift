import AppKit
import LittyCore
import OSLog

final class AppCoordinator: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "dev.litty.app", category: "lifecycle")
    private let telemetryReader = HardwareTelemetryReader()
    private let permissionManager = PermissionManager()
    private let inputTapEngine = InputTapEngine()
    private let helperXPCClient = HelperXPCClient()
    private let updateChecker = UpdateChecker()
    private var windowTilingModule: WindowTilingModule?
    private var cleanModeModule: CleanModeModule?
    private var screenshotModule: ScreenshotModule?
    private var hardwareControlModule: HardwareControlModule?
    private var config = AppConfig.load()

    private var menuBarController: MenuBarController?
    private var settingsWindowController: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        logger.notice("Litty starting (M4 — Full 6-Module Suite)")

        let tiling = WindowTilingModule(
            inputTapEngine: inputTapEngine,
            permissionManager: permissionManager,
            onCleanModeUnlocked: { [weak self] in
                self?.cleanModeModule?.deactivate()
            },
            onTapFailed: { [weak self] in
                guard let self else { return }
                if self.cleanModeModule?.isActive == true {
                    self.cleanModeModule?.deactivate()
                }
                self.menuBarController?.refreshNow()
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
                if self.config.screenshotEnabled {
                    self.screenshotModule?.setHotkeysEnabled(true)
                }
            }
        )
        self.cleanModeModule = cleanMode

        let screenshot = ScreenshotModule(permissionManager: permissionManager)
        screenshot.shouldSuppressCapture = { [weak self] in
            self?.cleanModeModule?.isActive == true
        }
        self.screenshotModule = screenshot

        let hwControl = HardwareControlModule(
            xpcClient: helperXPCClient,
            permissionManager: permissionManager,
            config: config
        )
        hwControl.onStateChanged = { [weak self] in
            self?.menuBarController?.refreshNow()
        }
        self.hardwareControlModule = hwControl
        hwControl.syncFromHelper()

        helperXPCClient.onSystemWake = { [weak self] in
            guard let self else { return }
            self.hardwareControlModule?.handleSystemWake()
            if self.config.windowTilingEnabled,
               self.cleanModeModule?.isActive != true,
               self.windowTilingModule?.isActive == false,
               self.permissionManager.isAccessibilityGranted
            {
                _ = self.windowTilingModule?.setEnabled(true, promptIfNeeded: false)
            }
            self.menuBarController?.refreshNow()
        }

        updateChecker.onStatusChanged = { [weak self] in
            self?.menuBarController?.refreshNow()
            self?.settingsWindowController?.refreshUpdateState()
        }
        updateChecker.checkIfDue(autoEnabled: config.autoCheckUpdates)

        if config.windowTilingEnabled {
            _ = tiling.setEnabled(true, promptIfNeeded: false)
        }
        if config.screenshotEnabled {
            screenshot.setHotkeysEnabled(true)
        }

        let menuBar = MenuBarController(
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
            readHardwareControlState: { [weak self] in
                self?.hardwareControlModule?.syncFromHelper()
                return self?.hardwareControlModule?.state
            },
            readAvailableUpdateVersion: { [weak self] in
                self?.updateChecker.status.availableVersion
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
            onEnableHelper: { [weak self] in
                self?.handleEnableHelper()
            },
            onToggleBatteryLimit: { [weak self] enabled, limit in
                guard let self else { return }
                self.config.batteryLimitPercent = limit
                self.config.save()
                self.hardwareControlModule?.setBatteryChargeLimit(enabled: enabled, limitPercent: limit)
            },
            onSetFansAuto: { [weak self] in
                self?.hardwareControlModule?.setFansAuto()
            },
            onSetFansManual: { [weak self] percent, fans in
                self?.hardwareControlModule?.setFansManual(percent: percent, fans: fans)
            },
            onToggleLidAwake: { [weak self] enabled, durationSeconds in
                guard let self else { return }
                self.config.lidAwakeDurationSeconds = durationSeconds
                self.config.save()
                self.hardwareControlModule?.setLidClosedAwake(enabled: enabled, durationSeconds: durationSeconds)
            },
            onOpenAccessibilitySettings: { [weak self] in
                self?.permissionManager.openAccessibilitySettings()
            },
            onOpenSettings: { [weak self] in
                self?.showSettings()
            },
            onOpenUpdate: { [weak self] in
                self?.menuBarController?.closePopover()
                self?.updateChecker.openReleasePage()
            },
            onPopoverOpened: { [weak self] in
                guard let self else { return }
                self.updateChecker.checkIfDue(autoEnabled: self.config.autoCheckUpdates)
            },
            onQuit: {
                NSApplication.shared.terminate(nil)
            }
        )
        self.menuBarController = menuBar

        let firstLaunchKey = AppConfig.defaultsKeyPrefix + "hasCompletedFirstLaunch"
        if !UserDefaults.standard.bool(forKey: firstLaunchKey) {
            UserDefaults.standard.set(true, forKey: firstLaunchKey)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.menuBarController?.openPopover()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        logger.notice("Litty terminating cleanly")
        cleanModeModule?.shutdown()
        screenshotModule?.shutdown()
        windowTilingModule?.shutdown()
        hardwareControlModule?.shutdown()
        menuBarController?.shutdown()
    }

    private func currentWindowTilingStatus() -> (enabledInConfig: Bool, isTapActive: Bool) {
        guard let tiling = windowTilingModule else { return (false, false) }
        if cleanModeModule?.isActive == true {
            return (config.windowTilingEnabled, tiling.isActive)
        }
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
        menuBarController?.refreshNow()
    }

    private func handleToggleScreenshotHotkeys(_ enabled: Bool) {
        config.screenshotEnabled = enabled
        config.save()
        screenshotModule?.setHotkeysEnabled(enabled)
        menuBarController?.refreshNow()
    }

    private func handleCaptureScreenshot(_ kind: ScreenshotModule.CaptureKind) {
        menuBarController?.closePopover()
        screenshotModule?.triggerCapture(kind, delayMilliseconds: 140, excludeOwnApp: true)
    }

    private func handleStartCleanMode() {
        menuBarController?.closePopover()
        screenshotModule?.setHotkeysEnabled(false)
        let result = cleanModeModule?.activate()
        if result != .active && config.screenshotEnabled {
            screenshotModule?.setHotkeysEnabled(true)
        }
    }

    private func handleEnableHelper() {
        guard let hw = hardwareControlModule else { return }
        hw.refreshHelperStatus()
        if hw.state.helperStatus == .enabled || hw.state.helperStatus == .requiresApproval {
            hw.enableHelper()
            return
        }

        menuBarController?.closePopover()
        NSApp.activate()

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Enable Hardware Helper?"
        alert.informativeText = """
        This installs an optional root helper to write AppleSMC battery and fan registers and pmset sleep settings.

        Litty enforces automatic thermal and battery cutoffs and reverts overrides on quit or crash, but hardware controls interact directly with low-level system registers and vary across Mac models and macOS updates.

        Provided "AS IS", without warranty of any kind, under the MIT License. The author and contributors are not responsible for system crashes, overheating, battery wear, data loss, or hardware damage. You use hardware controls at your own risk.
        """
        alert.addButton(withTitle: "I Understand, Enable")
        alert.addButton(withTitle: "Cancel")

        if alert.runModal() == .alertFirstButtonReturn {
            hw.enableHelper()
        }
    }

    private func showSettings() {
        menuBarController?.closePopover()
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(
                safetyLimits: config.safetyLimits,
                permissionManager: permissionManager,
                readAutoCheckUpdates: { [weak self] in
                    self?.config.autoCheckUpdates ?? true
                },
                onToggleAutoCheckUpdates: { [weak self] enabled in
                    guard let self else { return }
                    self.config.autoCheckUpdates = enabled
                    self.config.save()
                    if enabled {
                        self.updateChecker.checkIfDue(autoEnabled: true)
                    }
                    self.settingsWindowController?.refreshUpdateState()
                },
                readUpdateStatus: { [weak self] in
                    self?.updateChecker.status ?? .idle
                },
                currentVersionString: updateChecker.currentVersionString,
                onCheckForUpdates: { [weak self] in
                    self?.updateChecker.checkManually()
                },
                onOpenUpdate: { [weak self] in
                    self?.updateChecker.openReleasePage()
                },
                onUninstallHelper: { [weak self] in
                    self?.hardwareControlModule?.uninstallHelper()
                }
            )
        }
        settingsWindowController?.showAndRefresh()
    }
}
