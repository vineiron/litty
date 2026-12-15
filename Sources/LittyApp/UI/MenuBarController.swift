import AppKit
import LittyCore

final class MenuBarController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let dashboardVC: DashboardViewController

    private var config: AppConfig
    private let readTelemetry: () -> HardwareTelemetry?
    private let readPermissions: () -> PermissionSnapshot?
    private let readWindowTilingState: () -> (enabledInConfig: Bool, isTapActive: Bool)
    private let readScreenshotEnabled: () -> Bool
    private let readHardwareControlState: () -> HardwareControlState?

    private var pollTimer: Timer?

    init(
        config: AppConfig,
        readTelemetry: @escaping () -> HardwareTelemetry?,
        readPermissions: @escaping () -> PermissionSnapshot?,
        readWindowTilingState: @escaping () -> (enabledInConfig: Bool, isTapActive: Bool),
        readScreenshotEnabled: @escaping () -> Bool,
        readHardwareControlState: @escaping () -> HardwareControlState?,
        onToggleWindowTiling: @escaping (Bool) -> Void,
        onToggleScreenshotHotkeys: @escaping (Bool) -> Void,
        onCaptureScreenshot: @escaping (ScreenshotModule.CaptureKind) -> Void,
        onStartCleanMode: @escaping () -> Void,
        onEnableHelper: @escaping () -> Void,
        onToggleBatteryLimit: @escaping (Bool, Int) -> Void,
        onSetFansAuto: @escaping () -> Void,
        onSetFansManual: @escaping (Double, [FanSnapshot]) -> Void,
        onToggleLidAwake: @escaping (Bool, Int) -> Void,
        onOpenAccessibilitySettings: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.config = config
        self.readTelemetry = readTelemetry
        self.readPermissions = readPermissions
        self.readWindowTilingState = readWindowTilingState
        self.readScreenshotEnabled = readScreenshotEnabled
        self.readHardwareControlState = readHardwareControlState

        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        self.dashboardVC = DashboardViewController(
            onToggleWindowTiling: onToggleWindowTiling,
            onToggleScreenshotHotkeys: onToggleScreenshotHotkeys,
            onCaptureScreenshot: onCaptureScreenshot,
            onStartCleanMode: onStartCleanMode,
            onEnableHelper: onEnableHelper,
            onToggleBatteryLimit: onToggleBatteryLimit,
            onSetFansAuto: onSetFansAuto,
            onSetFansManual: onSetFansManual,
            onToggleLidAwake: onToggleLidAwake,
            onOpenAccessibilitySettings: onOpenAccessibilitySettings,
            onOpenSettings: onOpenSettings,
            onQuit: onQuit
        )

        super.init()

        configureStatusItem()
        configurePopover()
        updatePollingState()
        refreshNow()
    }

    func applyConfig(_ newConfig: AppConfig) {
        self.config = newConfig
        updatePollingState()
        refreshNow()
    }

    func closePopover() {
        if popover.isShown {
            popover.performClose(nil)
        }
    }

    func shutdown() {
        stopTimer()
        if popover.isShown {
            popover.performClose(nil)
        }
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        let channel = LittyChannel.currentMainBundle
        let image = LittyTheme.makeBrandTemplateImage(
            pointSize: 17,
            accessibilityDescription: channel.displayName
        )

        button.image = image
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        button.target = self
        button.action = #selector(togglePopover(_:))
    }

    private func configurePopover() {
        popover.contentSize = NSSize(width: LittyTheme.popoverWidth, height: 500)
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentViewController = dashboardVC
        dashboardVC.onPreferredHeightChanged = { [weak self] height in
            self?.popover.contentSize = NSSize(width: LittyTheme.popoverWidth, height: height)
        }
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            NSApp.activate()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            refreshNow()
            updatePollingState()
        }
    }

    // MARK: - NSPopoverDelegate

    func popoverDidShow(_ notification: Notification) {
        NSApp.activate()
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        updatePollingState()
    }

    // MARK: - Zero-Idle Polling Management

    private func updatePollingState() {
        let shouldPoll = popover.isShown || config.menuBarMode != .iconOnly
        if shouldPoll {
            startTimerIfNeeded()
        } else {
            stopTimer()
        }
    }

    private func startTimerIfNeeded() {
        guard pollTimer == nil else { return }
        let interval: TimeInterval = popover.isShown ? 1.5 : 4.0
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshNow()
            }
        }
        timer.tolerance = 0.25
        RunLoop.main.add(timer, forMode: .common)
        self.pollTimer = timer
    }

    private func stopTimer() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    func refreshNow() {
        guard let snapshot = readTelemetry() else { return }
        updateStatusBarTitle(from: snapshot)
        if popover.isShown {
            let tilingState = readWindowTilingState()
            dashboardVC.update(
                telemetry: snapshot,
                permissions: readPermissions(),
                windowTilingEnabled: tilingState.enabledInConfig,
                windowTilingActive: tilingState.isTapActive,
                screenshotHotkeysEnabled: readScreenshotEnabled(),
                hardwareControl: readHardwareControlState()
            )
        }
    }

    private func updateStatusBarTitle(from telemetry: HardwareTelemetry) {
        guard let button = statusItem.button else { return }
        switch config.menuBarMode {
        case .iconOnly:
            button.title = ""
        case .batteryPercent:
            if let pct = telemetry.battery?.chargePercent {
                button.title = " \(pct)%"
            } else {
                button.title = ""
            }
        case .socTemp:
            if let temp = telemetry.thermals.socPeakC ?? telemetry.battery?.temperatureC {
                button.title = String(format: " %.0f°", temp)
            } else {
                button.title = ""
            }
        }
    }
}
