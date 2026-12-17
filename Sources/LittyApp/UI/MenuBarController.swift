import AppKit
import LittyCore

final class MenuBarController: NSObject, NSPopoverDelegate {
    private enum IconVisualState: Equatable {
        case idle
        case dotCue(dark: Bool)
        case lidAwake
    }

    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let dashboardVC: DashboardViewController

    private let readTelemetry: () -> HardwareTelemetry?
    private let readWindowTilingState: () -> (enabledInConfig: Bool, isTapActive: Bool)
    private let readScreenshotEnabled: () -> Bool
    private let readHardwareControlState: () -> HardwareControlState?
    private let readAvailableUpdateVersion: () -> String?
    private let onSyncHardwareState: () -> Void
    private let onPopoverOpened: () -> Void

    private let defaultBrandImage: NSImage
    private let lidAwakeBrandImage: NSImage
    private let dotCueDarkImage: NSImage
    private let dotCueLightImage: NSImage
    private var lastIconState: IconVisualState = .idle

    private var pollTimer: Timer?
    private var outsideClickMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?

    init(
        readTelemetry: @escaping () -> HardwareTelemetry?,
        readWindowTilingState: @escaping () -> (enabledInConfig: Bool, isTapActive: Bool),
        readScreenshotEnabled: @escaping () -> Bool,
        readHardwareControlState: @escaping () -> HardwareControlState?,
        readAvailableUpdateVersion: @escaping () -> String?,
        onSyncHardwareState: @escaping () -> Void,
        onToggleWindowTiling: @escaping (Bool) -> Void,
        onToggleCapture: @escaping (Bool) -> Void,
        onCaptureScreenshot: @escaping (ScreenshotModule.CaptureKind) -> Void,
        onStartCleanMode: @escaping () -> Void,
        onEnableHelper: @escaping () -> Void,
        onToggleBatteryLimit: @escaping (Bool, Int) -> Void,
        onSetFansAuto: @escaping () -> Void,
        onSetFansManual: @escaping (Double, [FanSnapshot]) -> Void,
        onToggleLidAwake: @escaping (Bool, Int) -> Void,
        onDismissSafetyEvent: @escaping () -> Void,
        onOpenAccessibilitySettings: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onOpenUpdate: @escaping () -> Void,
        onPopoverOpened: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.readTelemetry = readTelemetry
        self.readWindowTilingState = readWindowTilingState
        self.readScreenshotEnabled = readScreenshotEnabled
        self.readHardwareControlState = readHardwareControlState
        self.readAvailableUpdateVersion = readAvailableUpdateVersion
        self.onSyncHardwareState = onSyncHardwareState
        self.onPopoverOpened = onPopoverOpened

        let channelName = LittyChannel.currentMainBundle.displayName
        let amber = NSColor(red: 1.0, green: 0.624, blue: 0.039, alpha: 1.0)
        self.defaultBrandImage = LittyTheme.makeBrandTemplateImage(
            pointSize: 17,
            accessibilityDescription: channelName
        )
        self.lidAwakeBrandImage = LittyTheme.makeBrandTintedImage(
            pointSize: 17,
            color: amber,
            accessibilityDescription: "\(channelName): Lid-Closed Awake Active"
        )
        self.dotCueDarkImage = LittyTheme.makeBrandTintedImage(
            pointSize: 17,
            color: NSColor.white.withAlphaComponent(0.95),
            dotColor: amber,
            accessibilityDescription: "\(channelName): Safety Cutoff Notice"
        )
        self.dotCueLightImage = LittyTheme.makeBrandTintedImage(
            pointSize: 17,
            color: NSColor.black.withAlphaComponent(0.88),
            dotColor: NSColor(red: 0.78, green: 0.42, blue: 0.0, alpha: 1.0),
            accessibilityDescription: "\(channelName): Safety Cutoff Notice"
        )

        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.popover = NSPopover()
        self.dashboardVC = DashboardViewController(
            onToggleWindowTiling: onToggleWindowTiling,
            onToggleCapture: onToggleCapture,
            onCaptureScreenshot: onCaptureScreenshot,
            onStartCleanMode: onStartCleanMode,
            onEnableHelper: onEnableHelper,
            onToggleBatteryLimit: onToggleBatteryLimit,
            onSetFansAuto: onSetFansAuto,
            onSetFansManual: onSetFansManual,
            onToggleLidAwake: onToggleLidAwake,
            onDismissSafetyEvent: onDismissSafetyEvent,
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

    @discardableResult
    func openPopover() -> Bool {
        guard !popover.isShown,
              let button = statusItem.button,
              let statusWindow = button.window,
              let screen = statusWindow.screen,
              screen.frame.intersects(statusWindow.frame),
              !button.bounds.isEmpty
        else {
            return false
        }
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        onSyncHardwareState()
        refreshNow()
        startTimerIfNeeded()
        return popover.isShown
    }

    func openPopoverWhenReady(
        attemptsRemaining: Int = 20,
        interval: TimeInterval = 0.15,
        onOpened: (() -> Void)? = nil
    ) {
        if popover.isShown || openPopover() {
            onOpened?()
            return
        }
        guard attemptsRemaining > 1 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + interval) { [weak self] in
            self?.openPopoverWhenReady(
                attemptsRemaining: attemptsRemaining - 1,
                interval: interval,
                onOpened: onOpened
            )
        }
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
        statusItem.autosaveName = "\(LittyChannel.currentMainBundle.appBundleIdentifier).statusItem"
        statusItem.isVisible = true
        guard let button = statusItem.button else { return }
        button.image = defaultBrandImage
        button.imagePosition = .imageOnly
        button.target = self
        button.action = #selector(togglePopover(_:))
    }

    private func configurePopover() {
        popover.contentSize = NSSize(width: LittyTheme.popoverWidth, height: 368)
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
            onSyncHardwareState()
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
                self?.onSyncHardwareState()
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
        updateStatusBarIcon(hardwareControl: hwState)

        guard popover.isShown, let snapshot = readTelemetry() else { return }
        let tilingState = readWindowTilingState()
        dashboardVC.update(
            telemetry: snapshot,
            windowTilingEnabled: tilingState.enabledInConfig,
            windowTilingActive: tilingState.isTapActive,
            screenshotHotkeysEnabled: readScreenshotEnabled(),
            hardwareControl: hwState,
            availableUpdateVersion: readAvailableUpdateVersion()
        )
    }

    private func updateStatusBarIcon(hardwareControl: HardwareControlState?) {
        let target: IconVisualState
        if hardwareControl?.lidAwakeEnabled == true {
            target = .lidAwake
        } else if hardwareControl?.hasUnacknowledgedSafetyEvent == true {
            let dark = LittyTheme.isDark(statusItem.button?.effectiveAppearance)
            target = .dotCue(dark: dark)
        } else {
            target = .idle
        }

        guard target != lastIconState else { return }
        lastIconState = target
        switch target {
        case .idle:
            statusItem.button?.image = defaultBrandImage
        case .lidAwake:
            statusItem.button?.image = lidAwakeBrandImage
        case let .dotCue(dark):
            statusItem.button?.image = dark ? dotCueDarkImage : dotCueLightImage
        }
    }
}
