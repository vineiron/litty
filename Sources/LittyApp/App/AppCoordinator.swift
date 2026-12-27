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
    private var helperOptInController: HelperOptInWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        logger.notice("Litty starting (Machined Instrument Suite)")

        let tiling = WindowTilingModule(
            inputTapEngine: inputTapEngine,
            permissionManager: permissionManager,
            onCleanModeUnlocked: { [weak self] in
                self?.cleanModeModule?.deactivate()
            },
            onTapFailed: { [weak self] in
                guard let self else { return }
                if self.cleanModeModule?.isActive == true {
                    self.cleanModeModule?.deactivate(playUnlockHaptic: false)
                }
                self.menuBarController?.refreshNow()
                self.settingsWindowController?.refreshState()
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
            self?.settingsWindowController?.refreshState()
        }
        self.hardwareControlModule = hwControl
        hwControl.applyStandingPreferencesOnLaunch()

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
            self.updateChecker.checkAfterWake { [weak self] in
                self?.config.autoCheckUpdates == true
            }
            self.menuBarController?.refreshNow()
        }

        updateChecker.onStatusChanged = { [weak self] in
            self?.menuBarController?.refreshNow()
            self?.settingsWindowController?.refreshUpdateState()
        }
        updateChecker.isPopoverOpen = { [weak self] in
            self?.menuBarController?.isPopoverOpen == true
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
            readWindowTilingState: { [weak self] in
                self?.currentWindowTilingStatus() ?? (false, false)
            },
            readScreenshotEnabled: { [weak self] in
                self?.config.screenshotEnabled ?? false
            },
            readHardwareControlState: { [weak self] in
                self?.hardwareControlModule?.state
            },
            readAvailableUpdateVersion: { [weak self] in
                self?.updateChecker.status.availableVersion
            },
            readShowsUpdateDot: { [weak self] in
                guard let self else { return false }
                return self.updateChecker.showsUpdateDot(autoEnabled: self.config.autoCheckUpdates)
            },
            onSyncHardwareState: { [weak self] in
                self?.hardwareControlModule?.syncFromHelper()
            },
            onToggleWindowTiling: { [weak self] enabled in
                self?.handleToggleWindowTiling(enabled)
            },
            onToggleCapture: { [weak self] enabled in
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
                self.config.batteryLimitEnabled = enabled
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
                let snap = enabled ? self.telemetryReader.readSnapshot() : nil
                self.hardwareControlModule?.setLidClosedAwake(
                    enabled: enabled,
                    durationSeconds: durationSeconds,
                    telemetry: snap
                )
            },
            onDismissSafetyEvent: { [weak self] in
                self?.hardwareControlModule?.dismissSafetyEvent()
            },
            onOpenAccessibilitySettings: { [weak self] in
                self?.openAccessibilityAndWatch()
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
                self.hardwareControlModule?.acknowledgeSafetyEventBadge()
                self.hardwareControlModule?.fetchLastSafetyEvent(markUnacknowledged: false)
                self.updateChecker.markUpdateSeen()
                self.updateChecker.checkIfDue(autoEnabled: self.config.autoCheckUpdates)
            },
            onQuit: {
                NSApplication.shared.terminate(nil)
            }
        )
        self.menuBarController = menuBar

        let firstLaunchKey = AppConfig.defaultsKeyPrefix + "hasCompletedFirstLaunch"
        let screenReopenKey = AppConfig.defaultsKeyPrefix + "pendingScreenRecordingReopenAt"
        let pendingScreenReopenAt = UserDefaults.standard.double(forKey: screenReopenKey)
        let isFreshScreenReopen = pendingScreenReopenAt > 0 && (Date().timeIntervalSince1970 - pendingScreenReopenAt) < 600
        if pendingScreenReopenAt > 0 && (!isFreshScreenReopen || permissionManager.isScreenRecordingGranted) {
            UserDefaults.standard.removeObject(forKey: screenReopenKey)
        }

        if !UserDefaults.standard.bool(forKey: firstLaunchKey) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                self?.menuBarController?.openPopoverWhenReady {
                    UserDefaults.standard.set(true, forKey: firstLaunchKey)
                }
            }
        } else if isFreshScreenReopen && permissionManager.isScreenRecordingGranted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                self?.menuBarController?.openPopoverWhenReady()
                LittyFloatingToast.shared.show(message: "Screen Capture ready")
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        logger.notice("Litty terminating cleanly")
        permissionManager.stopWatching()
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
            openAccessibilityAndWatch()
        }
        menuBarController?.refreshNow()
    }

    private func openAccessibilityAndWatch() {
        permissionManager.openAccessibilitySettings()
        permissionManager.watchForGrant(
            timeoutSeconds: 90.0,
            check: { [weak self] in
                self?.permissionManager.isAccessibilityGranted == true
            },
            onGranted: { [weak self] in
                guard let self else { return }
                if self.config.windowTilingEnabled && self.cleanModeModule?.isActive != true {
                    _ = self.windowTilingModule?.setEnabled(true, promptIfNeeded: false)
                }
                self.menuBarController?.refreshNow()
                self.settingsWindowController?.refreshState()
                LittyFloatingToast.shared.show(message: "Window Tiling ready")
            }
        )
    }

    private func handleToggleScreenshotHotkeys(_ enabled: Bool) {
        config.screenshotEnabled = enabled
        config.save()
        screenshotModule?.setHotkeysEnabled(enabled)
        menuBarController?.refreshNow()
        settingsWindowController?.refreshState()
    }

    private func handleCaptureScreenshot(_ kind: ScreenshotModule.CaptureKind) {
        guard config.screenshotEnabled else { return }
        menuBarController?.closePopover()
        screenshotModule?.triggerCapture(kind, delayMilliseconds: 140, excludeOwnApp: true)
    }

    private func handleStartCleanMode() {
        menuBarController?.closePopover()
        screenshotModule?.setHotkeysEnabled(false)
        let result = cleanModeModule?.activate()
        if result != .active {
            if config.screenshotEnabled {
                screenshotModule?.setHotkeysEnabled(true)
            }
            if result == .missingAccessibilityPermission {
                openAccessibilityAndWatch()
            }
        }
    }

    private func handleEnableHelper() {
        guard let hw = hardwareControlModule else { return }
        hw.refreshHelperStatus()
        switch hw.state.helperAvailability {
        case .ready, .verifying:
            return
        case .requiresApproval:
            permissionManager.openLoginItemsSettings()
            watchForHelperApproval()
            return
        case .signingRequired(isRegisteredInLoginItems: true):
            config.batteryLimitEnabled = false
            config.save()
            hw.uninstallHelper { ok in
                if ok {
                    LittyFloatingToast.shared.show(message: "Hardware Helper removed")
                }
            }
            return
        case .signingRequired(isRegisteredInLoginItems: false):
            menuBarController?.closePopover()
            if let url = URL(string: "https://github.com/vineiron/litty#build-from-source-full-features") {
                NSWorkspace.shared.open(url)
            }
            return
        case .unreachable:
            hw.retryHelperConnection()
            return
        case .notInstalled:
            break
        }

        menuBarController?.closePopover()

        if let existing = helperOptInController {
            existing.present()
            return
        }

        let optIn = HelperOptInWindowController(
            safetyLimits: config.safetyLimits,
            onConfirm: { [weak self] in
                guard let self, let hw = self.hardwareControlModule else { return }
                hw.enableHelper { reachable in
                    if reachable {
                        LittyFloatingToast.shared.show(message: "Hardware Controls ready")
                    }
                }
                if hw.state.helperAvailability == .requiresApproval {
                    self.watchForHelperApproval()
                }
            },
            onDismiss: { [weak self] in
                self?.helperOptInController = nil
            }
        )
        helperOptInController = optIn
        optIn.present()
    }

    private func watchForHelperApproval() {
        permissionManager.watchForGrant(
            timeoutSeconds: 90.0,
            check: { [weak self] in
                self?.helperXPCClient.isDaemonEnabled == true
            },
            onGranted: { [weak self] in
                guard let self else { return }
                self.hardwareControlModule?.verifyHelperReachability(restoreStandingBattery: true) { [weak self] reachable in
                    guard let self else { return }
                    self.menuBarController?.refreshNow()
                    self.settingsWindowController?.refreshState()
                    if reachable {
                        LittyFloatingToast.shared.show(message: "Hardware Controls enabled")
                    }
                }
            }
        )
    }

    private func showSettings() {
        menuBarController?.closePopover()
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(
                safetyLimits: config.safetyLimits,
                permissionManager: permissionManager,
                readHelperAvailability: { [weak self] in
                    self?.hardwareControlModule?.state.helperAvailability ?? .notInstalled
                },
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
                    self.menuBarController?.refreshNow()
                    self.settingsWindowController?.refreshUpdateState()
                },
                readUpdateStatus: { [weak self] in
                    self?.updateChecker.displayStatus ?? .idle
                },
                currentVersionString: updateChecker.currentVersionString,
                onCheckForUpdates: { [weak self] in
                    self?.updateChecker.checkManually()
                },
                onOpenUpdate: { [weak self] in
                    self?.updateChecker.openReleasePage()
                },
                onUninstallHelper: { [weak self] in
                    guard let self else { return }
                    self.config.batteryLimitEnabled = false
                    self.config.save()
                    self.hardwareControlModule?.uninstallHelper()
                }
            )
        }
        settingsWindowController?.showAndRefresh()
    }
}
