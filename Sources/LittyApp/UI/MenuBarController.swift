import AppKit
import LittyCore

final class MenuBarController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let dashboardVC: DashboardViewController

    private let readTelemetry: () -> HardwareTelemetry?
    private let readPermissions: () -> PermissionSnapshot?
    private let readWindowTilingState: () -> (enabledInConfig: Bool, isTapActive: Bool)
    private let readScreenshotEnabled: () -> Bool
    private let readHardwareControlState: () -> HardwareControlState?
    private let readAvailableUpdateVersion: () -> String?
    private let onPopoverOpened: () -> Void

    private let defaultBrandImage: NSImage
    private let lidAwakeBrandImage: NSImage
    private var isLidAwakeIconActive: Bool = false

    private var pollTimer: Timer?
    private var outsideClickMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?

    init(
        readTelemetry: @escaping () -> HardwareTelemetry?,
        readPermissions: @escaping () -> PermissionSnapshot?,
        readWindowTilingState: @escaping () -> (enabledInConfig: Bool, isTapActive: Bool),
        readScreenshotEnabled: @escaping () -> Bool,
        readHardwareControlState: @escaping () -> HardwareControlState?,
        readAvailableUpdateVersion: @escaping () -> String?,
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
        onOpenUpdate: @escaping () -> Void,
        onPopoverOpened: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.readTelemetry = readTelemetry
        self.readPermissions = readPermissions
        self.readWindowTilingState = readWindowTilingState
        self.readScreenshotEnabled = readScreenshotEnabled
        self.readHardwareControlState = readHardwareControlState
        self.readAvailableUpdateVersion = readAvailableUpdateVersion
        self.onPopoverOpened = onPopoverOpened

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

        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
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
            onOpenUpdate: onOpenUpdate,
            onQuit: onQuit
        )

        super.init()

        configureStatusItem()
        configurePopover()
        refreshNow()
    }

    func openPopover() {
        guard !popover.isShown, let button = statusItem.button else { return }
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        refreshNow()
        startTimerIfNeeded()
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
        button.imagePosition = .imageOnly
        button.target = self
        button.action = #selector(togglePopover(_:))
    }

    private func configurePopover() {
        popover.contentSize = NSSize(width: LittyTheme.popoverWidth, height: 396)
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
            startTimerIfNeeded()
        }
    }

    func popoverDidShow(_ notification: Notification) {
        NSApp.activate()
        popover.contentViewController?.view.window?.makeKey()
        installDismissMonitors()
        onPopoverOpened()
    }

    func popoverDidClose(_ notification: Notification) {
        removeDismissMonitors()
        stopTimer()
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

    private func startTimerIfNeeded() {
        guard pollTimer == nil else { return }
        let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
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

        guard popover.isShown, let snapshot = readTelemetry() else { return }
        let tilingState = readWindowTilingState()
        dashboardVC.update(
            telemetry: snapshot,
            permissions: readPermissions(),
            windowTilingEnabled: tilingState.enabledInConfig,
            windowTilingActive: tilingState.isTapActive,
            screenshotHotkeysEnabled: readScreenshotEnabled(),
            hardwareControl: hwState,
            availableUpdateVersion: readAvailableUpdateVersion()
        )
    }

    private func updateStatusBarIcon(lidAwakeActive: Bool) {
        guard lidAwakeActive != isLidAwakeIconActive else { return }
        isLidAwakeIconActive = lidAwakeActive
        statusItem.button?.image = lidAwakeActive ? lidAwakeBrandImage : defaultBrandImage
    }
}
