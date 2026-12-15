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
        let image = Self.makeBrandMenuBarImage(accessibilityDescription: channel.displayName)

        button.image = image
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        button.target = self
        button.action = #selector(togglePopover(_:))
    }

    /// Draws Litty's canonical I-1 ("Sharp Classic" Gauge Arc) directly as a crisp vector template image.
    /// Automatically adapts to Dark/Light macOS menu bars and @1x/@2x/@3x Retina displays.
    private static func makeBrandMenuBarImage(accessibilityDescription: String) -> NSImage {
        let size = NSSize(width: 17, height: 17)
        let image = NSImage(size: size, flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            let inset: CGFloat = 1.25
            let box = rect.insetBy(dx: inset, dy: inset)
            let center = CGPoint(x: box.midX, y: box.midY)
            let radius = box.width * 0.375
            let strokeW = box.width * 0.165

            let arc = CGMutablePath()
            arc.addArc(
                center: center,
                radius: radius,
                startAngle: 0.14,
                endAngle: -.pi / 2 - 0.14,
                clockwise: false
            )
            ctx.addPath(arc)
            ctx.setStrokeColor(NSColor.labelColor.cgColor)
            ctx.setLineWidth(strokeW)
            ctx.setLineCap(.butt)
            ctx.strokePath()

            let dotD = box.width * 0.215
            let dotX = center.x + radius * cos(-.pi / 4) - dotD / 2
            let dotY = center.y + radius * sin(-.pi / 4) - dotD / 2
            ctx.setFillColor(NSColor.labelColor.cgColor)
            ctx.fillEllipse(in: CGRect(x: dotX, y: dotY, width: dotD, height: dotD))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = accessibilityDescription
        return image
    }

    private func configurePopover() {
        popover.contentSize = NSSize(width: 336, height: 675)
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentViewController = dashboardVC
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            refreshNow()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApplication.shared.activate(ignoringOtherApps: true)
            updatePollingState()
        }
    }

    // MARK: - NSPopoverDelegate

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
