import AppKit
import LittyCore

final class MenuBarController: NSObject, NSPopoverDelegate {
    private struct IconVisualState: Equatable {
        var lidAwake = false
        var updateDot = false
    }

    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let dashboardVC: DashboardViewController

    private let readTelemetry: () -> HardwareTelemetry?
    private let readWindowTilingState: () -> (enabledInConfig: Bool, isTapActive: Bool)
    private let readScreenshotEnabled: () -> Bool
    private let readHardwareControlState: () -> HardwareControlState?
    private let readAvailableUpdateVersion: () -> String?
    private let readShowsUpdateDot: () -> Bool
    private let onSyncHardwareState: () -> Void
    private let onPopoverOpened: () -> Void

    private var lastIconState = IconVisualState()

    private var pollTimer: Timer?
    private var outsideClickMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?

    init(
        readTelemetry: @escaping () -> HardwareTelemetry?,
        readWindowTilingState: @escaping () -> (enabledInConfig: Bool, isTapActive: Bool),
        readScreenshotEnabled: @escaping () -> Bool,
        readHardwareControlState: @escaping () -> HardwareControlState?,
        readAvailableUpdateVersion: @escaping () -> String?,
        readShowsUpdateDot: @escaping () -> Bool,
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
        self.readShowsUpdateDot = readShowsUpdateDot
        self.onSyncHardwareState = onSyncHardwareState
        self.onPopoverOpened = onPopoverOpened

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

    var isPopoverOpen: Bool { popover.isShown }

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
        button.image = makeIcon(for: lastIconState)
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
        let target = IconVisualState(
            lidAwake: hardwareControl?.lidAwakeEnabled == true,
            updateDot: readShowsUpdateDot()
        )
        guard target != lastIconState else { return }
        lastIconState = target
        statusItem.button?.image = makeIcon(for: target)
    }

    private func makeIcon(for state: IconVisualState) -> NSImage {
        let details = [
            state.lidAwake ? "Lid-Closed Awake Active" : nil,
            state.updateDot ? "Update Available" : nil,
        ].compactMap { $0 }
        let channelName = LittyChannel.currentMainBundle.displayName
        return LittyTheme.makeMenuBarImage(
            tint: state.lidAwake ? NSColor(red: 1.0, green: 0.624, blue: 0.039, alpha: 1.0) : nil,
            showsUpdateDot: state.updateDot,
            accessibilityDescription: details.isEmpty
                ? channelName
                : "\(channelName): \(details.joined(separator: ", "))"
        )
    }
}
