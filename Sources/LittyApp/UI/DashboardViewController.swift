import AppKit
import LittyCore
import ServiceManagement

/// Pure AppKit compact menu bar popover dashboard hosting all 6 Litty modules.
/// Zero SwiftUI runtime overhead.
final class DashboardViewController: NSViewController {
    private let onToggleWindowTiling: (Bool) -> Void
    private let onToggleScreenshotHotkeys: (Bool) -> Void
    private let onCaptureScreenshot: (ScreenshotModule.CaptureKind) -> Void
    private let onStartCleanMode: () -> Void
    private let onEnableHelper: () -> Void
    private let onToggleBatteryLimit: (Bool, Int) -> Void
    private let onSetFansAuto: () -> Void
    private let onSetFansManual: (Double, [FanSnapshot]) -> Void
    private let onToggleLidAwake: (Bool, Int) -> Void
    private let onOpenAccessibilitySettings: () -> Void
    private let onOpenSettings: () -> Void
    private let onQuit: () -> Void

    private var latestFans: [FanSnapshot] = []

    // User-space module controls
    private let windowTilingSwitch = NSSwitch()
    private let windowTilingHintLabel = makeSecondaryLabel()
    private let grantAXButton = NSButton(title: "Grant AX", target: nil, action: nil)
    private let screenshotHotkeysSwitch = NSSwitch()
    private let screenshotHintLabel = makeSecondaryLabel()

    // Opt-in Privileged Helper banner & feedback
    private let helperBannerWrapper = NSStackView()
    private let helperBannerRow = NSStackView()
    private let helperBannerLabel = makeSecondaryLabel()
    private let helperDisclaimerLabel = makeSecondaryLabel()
    private let helperEnableBtn = NSButton(title: "Enable Helper", target: nil, action: nil)
    private let helperStatusMessageLabel = makeSecondaryLabel()

    // Battery telemetry + charge limit controls
    private let batteryPctLabel = makeMetricLabel(size: 20, weight: .semibold)
    private let batteryStatusLabel = makeSecondaryLabel()
    private let batteryHealthValue = makeValueLabel()
    private let batteryPowerValue = makeValueLabel()
    private let batteryTempValue = makeValueLabel()
    private let batteryBackendValue = makeValueLabel()
    private let batteryLimitRow = NSStackView()
    private let batteryLimitSwitch = NSSwitch()
    private let batteryLimitPopup = NSPopUpButton()

    // Thermal & Fan telemetry + control
    private let cpuTempValue = makeValueLabel()
    private let gpuTempValue = makeValueLabel()
    private let fansStack = NSStackView()
    private let fanControlStack = NSStackView()
    private let fanModeControl = NSSegmentedControl()
    private let fanSlider = NSSlider()
    private let fanSliderLabel = makeValueLabel()

    // Clamshell & Lid-Closed Keep-Awake
    private let lidStateValue = makeValueLabel()
    private let sleepStateValue = makeValueLabel()
    private let lidAwakeRow = NSStackView()
    private let lidAwakeSwitch = NSSwitch()
    private let lidDurationPopup = NSPopUpButton()

    // Footer permissions summary
    private let permissionSummaryLabel = makeSecondaryLabel()

    private static let batteryLimitChoices = [60, 70, 75, 80, 85, 90]
    private static let lidDurationChoices: [(title: String, seconds: Int)] = [
        ("1h", 3600),
        ("2h", 7200),
        ("4h", 14400),
        ("∞", 0),
    ]

    init(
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
        self.onToggleWindowTiling = onToggleWindowTiling
        self.onToggleScreenshotHotkeys = onToggleScreenshotHotkeys
        self.onCaptureScreenshot = onCaptureScreenshot
        self.onStartCleanMode = onStartCleanMode
        self.onEnableHelper = onEnableHelper
        self.onToggleBatteryLimit = onToggleBatteryLimit
        self.onSetFansAuto = onSetFansAuto
        self.onSetFansManual = onSetFansManual
        self.onToggleLidAwake = onToggleLidAwake
        self.onOpenAccessibilitySettings = onOpenAccessibilitySettings
        self.onOpenSettings = onOpenSettings
        self.onQuit = onQuit
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func loadView() {
        let root = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 336, height: 675))
        root.material = .popover
        root.blendingMode = .behindWindow
        root.state = .active

        let mainStack = NSStackView()
        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 9
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(mainStack)

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
            mainStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 14),
            mainStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -14),
            mainStack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -10),
        ])

        mainStack.addArrangedSubview(buildHeaderRow())
        mainStack.addArrangedSubview(makeDivider())
        mainStack.addArrangedSubview(buildModulesSection())
        mainStack.addArrangedSubview(makeDivider())
        mainStack.addArrangedSubview(buildHelperBannerSection())
        mainStack.addArrangedSubview(buildBatterySection())
        mainStack.addArrangedSubview(makeDivider())
        mainStack.addArrangedSubview(buildThermalFanSection())
        mainStack.addArrangedSubview(makeDivider())
        mainStack.addArrangedSubview(buildPowerLidSection())
        mainStack.addArrangedSubview(makeDivider())
        mainStack.addArrangedSubview(buildFooterRow())

        for view in mainStack.arrangedSubviews {
            view.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true
        }

        self.view = root
    }

    func update(
        telemetry: HardwareTelemetry,
        permissions: PermissionSnapshot?,
        windowTilingEnabled: Bool,
        windowTilingActive: Bool,
        screenshotHotkeysEnabled: Bool,
        hardwareControl: HardwareControlState?
    ) {
        latestFans = telemetry.fans

        // User-space modules
        screenshotHotkeysSwitch.state = screenshotHotkeysEnabled ? .on : .off
        screenshotHintLabel.stringValue = screenshotHotkeysEnabled
            ? "⌘⇧2 Area · ⌘⇧1 Screen · ⌘⇧6 Win"
            : "Hotkeys Off · Click below to snap"
        screenshotHintLabel.textColor = screenshotHotkeysEnabled ? .secondaryLabelColor : .tertiaryLabelColor

        windowTilingSwitch.state = windowTilingEnabled ? .on : .off
        if windowTilingActive {
            windowTilingHintLabel.stringValue = "⌃⌥ Arrows / Corners / ↵"
            windowTilingHintLabel.textColor = .secondaryLabelColor
            grantAXButton.isHidden = true
        } else if windowTilingEnabled {
            windowTilingHintLabel.stringValue = "Needs Accessibility permission"
            windowTilingHintLabel.textColor = .systemOrange
            grantAXButton.isHidden = false
        } else {
            windowTilingHintLabel.stringValue = "Off · ⌃⌥ Arrows / ↵"
            windowTilingHintLabel.textColor = .tertiaryLabelColor
            grantAXButton.isHidden = true
        }

        // Helper opt-in state
        let helperEnabled = (hardwareControl?.helperStatus == .enabled)
        helperBannerRow.isHidden = helperEnabled
        helperDisclaimerLabel.isHidden = helperEnabled
        if let status = hardwareControl?.helperStatus {
            if status == .requiresApproval {
                helperBannerLabel.stringValue = "Approve Litty in Login Items to unlock hardware controls"
                helperEnableBtn.title = "Open Settings"
            } else {
                helperBannerLabel.stringValue = "Hardware Controls (Opt-in Root Helper)"
                helperEnableBtn.title = "Enable Helper"
            }
        }

        if let msg = hardwareControl?.statusMessage, !msg.isEmpty {
            helperStatusMessageLabel.stringValue = msg
            helperStatusMessageLabel.isHidden = false
        } else {
            helperStatusMessageLabel.isHidden = true
        }

        // Battery telemetry + controls
        if let battery = telemetry.battery {
            batteryPctLabel.stringValue = "\(battery.chargePercent)%"
            batteryStatusLabel.stringValue = battery.statusText

            if let health = battery.healthPercent {
                batteryHealthValue.stringValue = String(format: "%.1f%% (%d cyc)", health, battery.cycleCount)
            } else {
                batteryHealthValue.stringValue = "\(battery.cycleCount) cycles"
            }

            let watts = battery.batteryPowerWatts
            let loadText = battery.systemLoadWatts > 0
                ? String(format: "%.1f W load", battery.systemLoadWatts)
                : String(format: "%+.1f W", watts)
            batteryPowerValue.stringValue = String(format: "%+.1f W · %@", watts, loadText)
            batteryTempValue.stringValue = String(format: "%.1f °C", battery.temperatureC)
        } else {
            batteryPctLabel.stringValue = "—"
            batteryStatusLabel.stringValue = "No battery detected"
            batteryHealthValue.stringValue = "—"
            batteryPowerValue.stringValue = "—"
            batteryTempValue.stringValue = "—"
        }
        batteryBackendValue.stringValue = telemetry.batteryBackend.displayName

        batteryLimitRow.isHidden = !helperEnabled
        if let hw = hardwareControl {
            batteryLimitSwitch.state = hw.batteryLimitEnabled ? .on : .off
            batteryLimitSwitch.isEnabled = telemetry.batteryBackend != .readOnlyNativeFallback
            if let idx = Self.batteryLimitChoices.firstIndex(of: hw.batteryLimitPercent) {
                batteryLimitPopup.selectItem(at: idx)
            }
        }

        // Thermals & Fans
        cpuTempValue.stringValue = telemetry.thermals.cpuMaxC.map { String(format: "%.1f °C", $0) } ?? "—"
        gpuTempValue.stringValue = telemetry.thermals.gpuMaxC.map { String(format: "%.1f °C", $0) } ?? "—"
        rebuildFansList(telemetry: telemetry)

        let showFanControls = helperEnabled && !telemetry.isFanless && !telemetry.fans.isEmpty
        fanControlStack.isHidden = !showFanControls
        if let hw = hardwareControl, showFanControls {
            fanModeControl.selectedSegment = hw.fanManualEnabled ? 1 : 0
            fanSlider.isEnabled = hw.fanManualEnabled
            fanSlider.doubleValue = hw.fanManualPercent
            fanSliderLabel.stringValue = hw.fanManualEnabled ? "\(Int(hw.fanManualPercent))%" : "Auto"
        }

        // Clamshell & Lid-Closed Awake
        if let clamshell = telemetry.clamshell {
            lidStateValue.stringValue = clamshell.isLidClosed ? "Closed" : "Open"
            sleepStateValue.stringValue = clamshell.isSleepDisabled ? "Disabled (Keep-Awake)" : "Normal"
            sleepStateValue.textColor = clamshell.isSleepDisabled ? .systemOrange : .labelColor
        } else {
            lidStateValue.stringValue = "—"
            sleepStateValue.stringValue = "—"
            sleepStateValue.textColor = .labelColor
        }

        lidAwakeRow.isHidden = !helperEnabled
        if let hw = hardwareControl {
            lidAwakeSwitch.state = hw.lidAwakeEnabled ? .on : .off
            if let idx = Self.lidDurationChoices.firstIndex(where: { $0.seconds == hw.lidAwakeDurationSeconds }) {
                lidDurationPopup.selectItem(at: idx)
            }
        }

        if let permissions {
            let ax = permissions.accessibility == .granted ? "AX ✓" : "AX —"
            let sr = permissions.screenRecording == .granted ? "Screen ✓" : "Screen —"
            let hl = permissions.privilegedHelper == .granted ? "Helper ✓" : "Helper —"
            permissionSummaryLabel.stringValue = "\(ax) · \(sr) · \(hl)"
        }
    }

    // MARK: - Section Builders

    private func buildHeaderRow() -> NSView {
        let channel = LittyChannel.currentMainBundle
        let title = NSTextField(labelWithString: channel.displayName)
        title.font = .systemFont(ofSize: 15, weight: .semibold)

        let badge = NSTextField(labelWithString: channel.isDev ? "DEV · v0.1" : "v0.1")
        badge.font = .monospacedSystemFont(ofSize: 10, weight: .semibold)
        badge.textColor = channel.isDev ? .systemOrange : .secondaryLabelColor

        let leftStack = NSStackView(views: [title, badge])
        leftStack.orientation = .horizontal
        leftStack.alignment = .firstBaseline
        leftStack.spacing = 6

        let settingsBtn = NSButton(
            image: NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Settings")!,
            target: self,
            action: #selector(handleOpenSettings)
        )
        settingsBtn.bezelStyle = .accessoryBarAction
        settingsBtn.isBordered = false
        settingsBtn.toolTip = "Settings"

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [leftStack, spacer, settingsBtn])
        row.orientation = .horizontal
        row.alignment = .centerY
        return row
    }

    private func buildModulesSection() -> NSView {
        let section = NSStackView()
        section.orientation = .vertical
        section.alignment = .leading
        section.spacing = 6

        section.addArrangedSubview(makeSectionTitle("WORKSPACE TOOLS"))

        // Window Tiling
        let title = NSTextField(labelWithString: "Window Tiling")
        title.font = .systemFont(ofSize: 12.5, weight: .medium)
        let textStack = NSStackView(views: [title, windowTilingHintLabel])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1

        windowTilingSwitch.controlSize = .small
        windowTilingSwitch.target = self
        windowTilingSwitch.action = #selector(handleWindowTilingToggle)

        grantAXButton.bezelStyle = .rounded
        grantAXButton.controlSize = .mini
        grantAXButton.target = self
        grantAXButton.action = #selector(handleGrantAccessibility)
        grantAXButton.isHidden = true

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let tilingRow = NSStackView(views: [textStack, spacer, grantAXButton, windowTilingSwitch])
        tilingRow.orientation = .horizontal
        tilingRow.alignment = .centerY
        tilingRow.spacing = 6
        section.addArrangedSubview(tilingRow)
        tilingRow.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true

        // Clean Mode
        let cleanTitle = NSTextField(labelWithString: "Physical Clean Mode")
        cleanTitle.font = .systemFont(ofSize: 12.5, weight: .medium)
        let cleanSub = Self.makeSecondaryLabel()
        cleanSub.stringValue = "Hold Esc 2.5s to unlock"
        let cleanTextStack = NSStackView(views: [cleanTitle, cleanSub])
        cleanTextStack.orientation = .vertical
        cleanTextStack.alignment = .leading
        cleanTextStack.spacing = 1

        let cleanBtn = NSButton(title: "Start Clean", target: self, action: #selector(handleStartCleanMode))
        cleanBtn.bezelStyle = .rounded
        cleanBtn.controlSize = .small

        let cleanSpacer = NSView()
        cleanSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let cleanRow = NSStackView(views: [cleanTextStack, cleanSpacer, cleanBtn])
        cleanRow.orientation = .horizontal
        cleanRow.alignment = .centerY
        section.addArrangedSubview(cleanRow)
        cleanRow.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true

        // Screenshot & Annotator
        let shotTitle = NSTextField(labelWithString: "Screenshot Hotkeys")
        shotTitle.font = .systemFont(ofSize: 12.5, weight: .medium)
        let shotTextStack = NSStackView(views: [shotTitle, screenshotHintLabel])
        shotTextStack.orientation = .vertical
        shotTextStack.alignment = .leading
        shotTextStack.spacing = 1

        screenshotHotkeysSwitch.controlSize = .small
        screenshotHotkeysSwitch.target = self
        screenshotHotkeysSwitch.action = #selector(handleScreenshotHotkeysToggle)

        let shotSpacer = NSView()
        shotSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let shotHeaderRow = NSStackView(views: [shotTextStack, shotSpacer, screenshotHotkeysSwitch])
        shotHeaderRow.orientation = .horizontal
        shotHeaderRow.alignment = .centerY

        let areaBtn = NSButton(title: "Area", target: self, action: #selector(handleCaptureArea))
        let screenBtn = NSButton(title: "Fullscreen", target: self, action: #selector(handleCaptureFullscreen))
        let winBtn = NSButton(title: "Window", target: self, action: #selector(handleCaptureWindow))
        for btn in [areaBtn, screenBtn, winBtn] {
            btn.bezelStyle = .rounded
            btn.controlSize = .small
        }

        let shotBtnsRow = NSStackView(views: [areaBtn, screenBtn, winBtn])
        shotBtnsRow.orientation = .horizontal
        shotBtnsRow.distribution = .fillEqually
        shotBtnsRow.spacing = 6

        section.addArrangedSubview(shotHeaderRow)
        section.addArrangedSubview(shotBtnsRow)
        shotHeaderRow.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true
        shotBtnsRow.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true

        return section
    }

    private func buildHelperBannerSection() -> NSView {
        helperBannerWrapper.orientation = .vertical
        helperBannerWrapper.alignment = .leading
        helperBannerWrapper.spacing = 3

        helperBannerLabel.stringValue = "Hardware Controls (Opt-in Root Helper)"
        helperBannerLabel.lineBreakMode = .byTruncatingTail

        helperDisclaimerLabel.stringValue = "Auto-reverts on quit/crash · Provided as-is (MIT)"
        helperDisclaimerLabel.font = .systemFont(ofSize: 10)
        helperDisclaimerLabel.textColor = .tertiaryLabelColor

        helperEnableBtn.bezelStyle = .rounded
        helperEnableBtn.controlSize = .small
        helperEnableBtn.target = self
        helperEnableBtn.action = #selector(handleEnableHelper)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        helperBannerRow.orientation = .horizontal
        helperBannerRow.alignment = .centerY
        helperBannerRow.spacing = 6
        helperBannerRow.addArrangedSubview(helperBannerLabel)
        helperBannerRow.addArrangedSubview(spacer)
        helperBannerRow.addArrangedSubview(helperEnableBtn)

        helperStatusMessageLabel.textColor = .systemBlue
        helperStatusMessageLabel.maximumNumberOfLines = 2
        helperStatusMessageLabel.isHidden = true

        helperBannerWrapper.addArrangedSubview(helperBannerRow)
        helperBannerWrapper.addArrangedSubview(helperDisclaimerLabel)
        helperBannerWrapper.addArrangedSubview(helperStatusMessageLabel)
        helperBannerRow.widthAnchor.constraint(equalTo: helperBannerWrapper.widthAnchor).isActive = true
        helperDisclaimerLabel.widthAnchor.constraint(equalTo: helperBannerWrapper.widthAnchor).isActive = true
        helperStatusMessageLabel.widthAnchor.constraint(equalTo: helperBannerWrapper.widthAnchor).isActive = true
        return helperBannerWrapper
    }

    private func buildBatterySection() -> NSView {
        let section = NSStackView()
        section.orientation = .vertical
        section.alignment = .leading
        section.spacing = 4

        section.addArrangedSubview(makeSectionTitle("BATTERY & POWER"))

        let topRow = NSStackView(views: [batteryPctLabel, batteryStatusLabel])
        topRow.orientation = .horizontal
        topRow.alignment = .firstBaseline
        topRow.spacing = 8
        section.addArrangedSubview(topRow)

        section.addArrangedSubview(makeKeyValueRow("Health", valueLabel: batteryHealthValue))
        section.addArrangedSubview(makeKeyValueRow("Power", valueLabel: batteryPowerValue))
        section.addArrangedSubview(makeKeyValueRow("Battery Temp", valueLabel: batteryTempValue))
        section.addArrangedSubview(makeKeyValueRow("SMC Backend", valueLabel: batteryBackendValue))

        // Charge Limit Control Row (visible when helper is enabled)
        let capLabel = NSTextField(labelWithString: "Charge Limit")
        capLabel.font = .systemFont(ofSize: 12, weight: .medium)

        batteryLimitPopup.controlSize = .small
        for pct in Self.batteryLimitChoices {
            batteryLimitPopup.addItem(withTitle: "\(pct)%")
            batteryLimitPopup.lastItem?.tag = pct
        }
        batteryLimitPopup.target = self
        batteryLimitPopup.action = #selector(handleBatteryLimitChanged)

        batteryLimitSwitch.controlSize = .small
        batteryLimitSwitch.target = self
        batteryLimitSwitch.action = #selector(handleBatteryLimitChanged)

        let capSpacer = NSView()
        capSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        batteryLimitRow.orientation = .horizontal
        batteryLimitRow.alignment = .centerY
        batteryLimitRow.spacing = 6
        batteryLimitRow.addArrangedSubview(capLabel)
        batteryLimitRow.addArrangedSubview(capSpacer)
        batteryLimitRow.addArrangedSubview(batteryLimitPopup)
        batteryLimitRow.addArrangedSubview(batteryLimitSwitch)
        batteryLimitRow.isHidden = true
        section.addArrangedSubview(batteryLimitRow)

        for v in section.arrangedSubviews {
            v.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true
        }
        return section
    }

    private func buildThermalFanSection() -> NSView {
        let section = NSStackView()
        section.orientation = .vertical
        section.alignment = .leading
        section.spacing = 4

        section.addArrangedSubview(makeSectionTitle("THERMALS & FANS"))
        section.addArrangedSubview(makeKeyValueRow("CPU Peak", valueLabel: cpuTempValue))
        section.addArrangedSubview(makeKeyValueRow("GPU Peak", valueLabel: gpuTempValue))

        fansStack.orientation = .vertical
        fansStack.alignment = .leading
        fansStack.spacing = 3
        section.addArrangedSubview(fansStack)

        // Fan Auto / Manual Control (visible when helper enabled + physical fans present)
        fanModeControl.segmentCount = 2
        fanModeControl.setLabel("Auto", forSegment: 0)
        fanModeControl.setLabel("Manual", forSegment: 1)
        fanModeControl.trackingMode = .selectOne
        fanModeControl.controlSize = .small
        fanModeControl.selectedSegment = 0
        fanModeControl.target = self
        fanModeControl.action = #selector(handleFanModeChanged)

        fanSlider.minValue = 0
        fanSlider.maxValue = 100
        fanSlider.doubleValue = 40
        fanSlider.isContinuous = false
        fanSlider.controlSize = .small
        fanSlider.target = self
        fanSlider.action = #selector(handleFanSliderChanged)

        let fanCtrlRow = NSStackView(views: [fanModeControl, fanSlider, fanSliderLabel])
        fanCtrlRow.orientation = .horizontal
        fanCtrlRow.alignment = .centerY
        fanCtrlRow.spacing = 6

        fanControlStack.orientation = .vertical
        fanControlStack.alignment = .leading
        fanControlStack.spacing = 3
        fanControlStack.addArrangedSubview(fanCtrlRow)
        fanCtrlRow.widthAnchor.constraint(equalTo: fanControlStack.widthAnchor).isActive = true
        fanControlStack.isHidden = true
        section.addArrangedSubview(fanControlStack)

        for v in section.arrangedSubviews {
            v.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true
        }
        return section
    }

    private func buildPowerLidSection() -> NSView {
        let section = NSStackView()
        section.orientation = .vertical
        section.alignment = .leading
        section.spacing = 4

        section.addArrangedSubview(makeSectionTitle("CLAMSHELL & SLEEP"))
        section.addArrangedSubview(makeKeyValueRow("Lid State", valueLabel: lidStateValue))
        section.addArrangedSubview(makeKeyValueRow("System Sleep", valueLabel: sleepStateValue))

        let awakeLabel = NSTextField(labelWithString: "Keep Awake (Lid Closed)")
        awakeLabel.font = .systemFont(ofSize: 12, weight: .medium)

        lidDurationPopup.controlSize = .small
        for item in Self.lidDurationChoices {
            lidDurationPopup.addItem(withTitle: item.title)
            lidDurationPopup.lastItem?.tag = item.seconds
        }
        lidDurationPopup.target = self
        lidDurationPopup.action = #selector(handleLidAwakeChanged)

        lidAwakeSwitch.controlSize = .small
        lidAwakeSwitch.target = self
        lidAwakeSwitch.action = #selector(handleLidAwakeChanged)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        lidAwakeRow.orientation = .horizontal
        lidAwakeRow.alignment = .centerY
        lidAwakeRow.spacing = 6
        lidAwakeRow.addArrangedSubview(awakeLabel)
        lidAwakeRow.addArrangedSubview(spacer)
        lidAwakeRow.addArrangedSubview(lidDurationPopup)
        lidAwakeRow.addArrangedSubview(lidAwakeSwitch)
        lidAwakeRow.isHidden = true
        section.addArrangedSubview(lidAwakeRow)

        for v in section.arrangedSubviews {
            v.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true
        }
        return section
    }

    private func buildFooterRow() -> NSView {
        let quitBtn = NSButton(title: "Quit Litty", target: self, action: #selector(handleQuit))
        quitBtn.bezelStyle = .rounded
        quitBtn.controlSize = .small

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [permissionSummaryLabel, spacer, quitBtn])
        row.orientation = .horizontal
        row.alignment = .centerY
        return row
    }

    private func rebuildFansList(telemetry: HardwareTelemetry) {
        for view in fansStack.arrangedSubviews {
            fansStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        if telemetry.isFanless {
            let label = Self.makeSecondaryLabel()
            label.stringValue = "Fanless Mac (no physical fans)"
            fansStack.addArrangedSubview(label)
            return
        }

        if telemetry.fans.isEmpty {
            let label = Self.makeSecondaryLabel()
            label.stringValue = telemetry.smcAvailable ? "No fans reported" : "AppleSMC unavailable"
            fansStack.addArrangedSubview(label)
            return
        }

        for fan in telemetry.fans {
            let mode = fan.isManualMode ? "Manual" : "Auto"
            let valLabel = Self.makeValueLabel()
            valLabel.stringValue = String(
                format: "%.0f RPM (%.0f–%.0f) · %@",
                fan.actualRPM,
                fan.minRPM,
                fan.maxRPM,
                mode
            )
            let row = makeKeyValueRow("Fan \(fan.index + 1)", valueLabel: valLabel)
            fansStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: fansStack.widthAnchor).isActive = true
        }
    }

    // MARK: - Actions

    @objc private func handleWindowTilingToggle() {
        onToggleWindowTiling(windowTilingSwitch.state == .on)
    }

    @objc private func handleStartCleanMode() {
        onStartCleanMode()
    }

    @objc private func handleScreenshotHotkeysToggle() {
        onToggleScreenshotHotkeys(screenshotHotkeysSwitch.state == .on)
    }

    @objc private func handleCaptureArea() {
        onCaptureScreenshot(.area)
    }

    @objc private func handleCaptureFullscreen() {
        onCaptureScreenshot(.fullscreen)
    }

    @objc private func handleCaptureWindow() {
        onCaptureScreenshot(.window)
    }

    @objc private func handleEnableHelper() {
        onEnableHelper()
    }

    @objc private func handleBatteryLimitChanged() {
        let limit = batteryLimitPopup.selectedItem?.tag ?? 80
        onToggleBatteryLimit(batteryLimitSwitch.state == .on, limit)
    }

    @objc private func handleFanModeChanged() {
        if fanModeControl.selectedSegment == 0 {
            onSetFansAuto()
        } else {
            onSetFansManual(fanSlider.doubleValue, latestFans)
        }
    }

    @objc private func handleFanSliderChanged() {
        guard fanModeControl.selectedSegment == 1 else { return }
        onSetFansManual(fanSlider.doubleValue, latestFans)
    }

    @objc private func handleLidAwakeChanged() {
        let duration = lidDurationPopup.selectedItem?.tag ?? 7200
        onToggleLidAwake(lidAwakeSwitch.state == .on, duration)
    }

    @objc private func handleGrantAccessibility() {
        onOpenAccessibilitySettings()
    }

    @objc private func handleOpenSettings() {
        onOpenSettings()
    }

    @objc private func handleQuit() {
        onQuit()
    }

    // MARK: - Pure AppKit UI Helpers

    private func makeSectionTitle(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 10, weight: .semibold)
        label.textColor = .tertiaryLabelColor
        return label
    }

    private func makeKeyValueRow(_ key: String, valueLabel: NSTextField) -> NSView {
        let keyLabel = NSTextField(labelWithString: key)
        keyLabel.font = .systemFont(ofSize: 12, weight: .regular)
        keyLabel.textColor = .secondaryLabelColor

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [keyLabel, spacer, valueLabel])
        row.orientation = .horizontal
        row.alignment = .firstBaseline
        return row
    }

    private func makeDivider() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        return box
    }

    private static func makeMetricLabel(size: CGFloat, weight: NSFont.Weight) -> NSTextField {
        let label = NSTextField(labelWithString: "—")
        label.font = .monospacedDigitSystemFont(ofSize: size, weight: weight)
        return label
    }

    private static func makeValueLabel() -> NSTextField {
        let label = NSTextField(labelWithString: "—")
        label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        label.alignment = .right
        return label
    }

    private static func makeSecondaryLabel() -> NSTextField {
        let label = NSTextField(labelWithString: "")
        label.font = .systemFont(ofSize: 11, weight: .regular)
        label.textColor = .secondaryLabelColor
        return label
    }
}
