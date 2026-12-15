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

    private let defaultBrandImage: NSImage
    private let lidAwakeBrandImage: NSImage
    private var isLidAwakeIconActive: Bool = false

    private var pollTimer: Timer?
    private var outsideClickMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?

    init(
        config: AppConfig,
        readTelemetry: @escaping () -> HardwareTelemetry?,
        readPermissions: @escaping () -> PermissionSnapshot?,
        readWindowTilingState: @escaping () -> (enabledInConfig: Bool, isTapActive: Bool),
        readScreenshotEnabled: @escaping () -> Bool,
        readHardwareControlState: @escaping () -> HardwareControlState?,
        onToggleWindowTiling: @escaping (Bool) -> Void,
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

        let channelName = LittyChannel.currentMainBundle.displayName
        self.defaultBrandImage = LittyTheme.makeBrandTemplateImage(
            pointSize: 17,
            accessibilityDescription: channelName
        )
        self.lidAwakeBrandImage = LittyTheme.makeBrandTintedImage(
            pointSize: 17,
            color: NSColor(red: 1.0, green: 0.624, blue: 0.039, alpha: 1.0),
            accessibilityDescription: "\(channelName) — Lid-Closed Awake Active"
        )

        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        self.dashboardVC = DashboardViewController(
            onToggleWindowTiling: onToggleWindowTiling,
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
        removeDismissMonitors()
        if popover.isShown {
            popover.performClose(nil)
        }
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        button.image = defaultBrandImage
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        button.target = self
        button.action = #selector(togglePopover(_:))
    }

    private func configurePopover() {
        popover.contentSize = NSSize(width: LittyTheme.popoverWidth, height: 376)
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

    // MARK: - NSPopoverDelegate & Reliable Auto-Dismiss

    func popoverDidShow(_ notification: Notification) {
        NSApp.activate()
        popover.contentViewController?.view.window?.makeKey()
        installDismissMonitors()
    }

    func popoverDidClose(_ notification: Notification) {
        removeDismissMonitors()
        updatePollingState()
    }

    private func installDismissMonitors() {
        removeDismissMonitors()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                self?.closePopover()
            }
        }
        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.closePopover()
            }
        }
    }

    private func removeDismissMonitors() {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
        if let observer = resignActiveObserver {
            NotificationCenter.default.removeObserver(observer)
            resignActiveObserver = nil
        }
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
        let hwState = readHardwareControlState()
        updateStatusBarIcon(lidAwakeActive: hwState?.lidAwakeEnabled == true)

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
                hardwareControl: hwState
            )
        }
    }

    private func updateStatusBarIcon(lidAwakeActive: Bool) {
        guard lidAwakeActive != isLidAwakeIconActive else { return }
        isLidAwakeIconActive = lidAwakeActive
        statusItem.button?.image = lidAwakeActive ? lidAwakeBrandImage : defaultBrandImage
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
