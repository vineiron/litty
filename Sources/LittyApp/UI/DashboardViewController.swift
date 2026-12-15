import AppKit
import LittyCore
import ServiceManagement

/// Pure AppKit compact menu bar instrument deck hosting all 6 Litty modules.
/// Built exclusively on `LittyTheme` primitives — zero SwiftUI runtime overhead.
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

    var onPreferredHeightChanged: ((CGFloat) -> Void)?

    private var latestFans: [FanSnapshot] = []
    private var isDraggingFanSlider: Bool = false
    private let mainStack = NSStackView()
    private var lastReportedHeight: CGFloat = 0

    // Header
    private let headerStatusPill = LittyStatusPill(text: "ALL AUTO", accent: nil)

    // 3-up Hero Telemetry Strip
    private let batteryTile = LittyMetricTile(title: "BATTERY")
    private let thermalTile = LittyMetricTile(title: "THERMAL")
    private let fanTile = LittyMetricTile(title: "FANS")

    // Workspace Card
    private let screenshotHotkeysSwitch = NSSwitch()
    private let windowTilingSwitch = NSSwitch()
    private let tilingKeycap = LittyKeycapView("⌃⌥ ←→↑↓ ↵")
    private lazy var grantAXButton = LittyTactileButton(style: .compactPill(title: "Grant AX")) { [weak self] in
        self?.onOpenAccessibilitySettings()
    }

    // Hardware Controls Card
    private let hardwareHeader = LittySectionHeader(title: "HARDWARE CONTROLS", trailing: "Fail-safe active")
    private let hardwareCard = LittyCardView()

    // Opt-in state (shown when Helper is not enabled)
    private let helperOptInStack = NSStackView()
    private let helperBannerTitle = NSTextField(labelWithString: "Unlock MacBook Hardware Controls")
    private let helperBannerSub = NSTextField(wrappingLabelWithString: "Battery Charge Limit · Fan Speed · Lid-Closed Awake\nAuto-reverts on quit/crash · Provided as-is (MIT)")
    private lazy var helperEnableBtn = LittyTactileButton(style: .compactPill(title: "Enable Helper")) { [weak self] in
        self?.onEnableHelper()
    }

    // Active hardware rows (shown when Helper is enabled)
    private let hardwareControlsStack = NSStackView()

    private let batterySubLabel = NSTextField(labelWithString: "Health —")
    private let batteryLimitPopup = NSPopUpButton()
    private let batteryLimitSwitch = NSSwitch()

    private let fanSectionWrapper = NSStackView()
    private let fanModeControl = NSSegmentedControl()
    private let fanSliderRow = NSStackView()
    private let fanSlider = NSSlider()
    private let fanSliderLabel = NSTextField(labelWithString: "Auto")

    private let lidSubLabel = NSTextField(labelWithString: "Runs agents with lid closed")
    private let lidDurationPopup = NSPopUpButton()
    private let lidAwakeSwitch = NSSwitch()

    private let helperStatusMessageLabel = NSTextField(wrappingLabelWithString: "")

    // Quiet Footer
    private let axDot = LittyPermissionDot(name: "AX")
    private let screenDot = LittyPermissionDot(name: "Screen")
    private let helperDot = LittyPermissionDot(name: "Helper")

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
        let root = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: LittyTheme.popoverWidth, height: 500))
        root.material = .popover
        root.blendingMode = .behindWindow
        root.state = .active

        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 10
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(mainStack)

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: root.topAnchor, constant: LittyTheme.outerPadding),
            mainStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: LittyTheme.outerPadding),
            mainStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -LittyTheme.outerPadding),
            mainStack.widthAnchor.constraint(equalToConstant: LittyTheme.popoverWidth - LittyTheme.outerPadding * 2),
            mainStack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -LittyTheme.outerPadding),
        ])

        let header = buildHeaderBar()
        let telemetryStrip = buildTelemetryStrip()
        let wsHeader = LittySectionHeader(title: "WORKSPACE")
        let wsCard = buildWorkspaceCard()
        let hwCard = buildHardwareCard()
        let footer = buildFooterBar()

        for v in [header, telemetryStrip, wsHeader, wsCard, hardwareHeader, hwCard, footer] {
            mainStack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true
        }
        mainStack.setCustomSpacing(5, after: wsHeader)
        mainStack.setCustomSpacing(5, after: hardwareHeader)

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
        let dark = LittyTheme.isDark(view.effectiveAppearance)

        // 1. Header active override summary pill
        let activeCount = [
            hardwareControl?.batteryLimitEnabled ?? false,
            hardwareControl?.fanManualEnabled ?? false,
            hardwareControl?.lidAwakeEnabled ?? false,
        ].filter { $0 }.count

        if activeCount > 0 {
            headerStatusPill.update(
                text: "\(activeCount) ACTIVE",
                accent: (hardwareControl?.lidAwakeEnabled == true) ? .caution : .nominal
            )
        } else if LittyChannel.currentMainBundle.isDev {
            headerStatusPill.update(text: "DEV · AUTO", accent: nil)
        } else {
            headerStatusPill.update(text: "ALL AUTO", accent: nil)
        }

        // 2. Top 3-up Hero Telemetry Strip
        updateBatteryTile(telemetry: telemetry, hardwareControl: hardwareControl)
        updateThermalTile(telemetry: telemetry)
        updateFanTile(telemetry: telemetry, hardwareControl: hardwareControl)

        // 3. Workspace controls
        screenshotHotkeysSwitch.state = screenshotHotkeysEnabled ? .on : .off
        windowTilingSwitch.state = windowTilingEnabled ? .on : .off

        let needsAX = windowTilingEnabled && !windowTilingActive
        grantAXButton.isHidden = !needsAX
        tilingKeycap.isHidden = needsAX

        // 4. Hardware Controls Card
        let helperEnabled = (hardwareControl?.helperStatus == .enabled)
        helperOptInStack.isHidden = helperEnabled
        hardwareControlsStack.isHidden = !helperEnabled
        hardwareHeader.setTrailing(helperEnabled ? "Fail-safe active" : "Opt-in helper")

        if !helperEnabled {
            if hardwareControl?.helperStatus == .requiresApproval {
                helperBannerTitle.stringValue = "Approve Helper in Login Items"
                helperEnableBtn.titleText = "Open Settings"
            } else {
                helperBannerTitle.stringValue = "Unlock MacBook Hardware Controls"
                helperEnableBtn.titleText = "Enable Helper"
            }
        } else if let hw = hardwareControl {
            // Battery row
            if let b = telemetry.battery {
                if let health = b.healthPercent {
                    batterySubLabel.stringValue = String(format: "Health %.1f%% · %d cyc · %@", health, b.cycleCount, telemetry.batteryBackend.shortLabel)
                } else {
                    batterySubLabel.stringValue = "\(b.cycleCount) cyc · \(telemetry.batteryBackend.shortLabel)"
                }
            } else {
                batterySubLabel.stringValue = "No battery detected"
            }
            batteryLimitSwitch.state = hw.batteryLimitEnabled ? .on : .off
            batteryLimitSwitch.isEnabled = telemetry.batteryBackend != .readOnlyNativeFallback
            if let idx = Self.batteryLimitChoices.firstIndex(of: hw.batteryLimitPercent) {
                batteryLimitPopup.selectItem(at: idx)
            }

            // Fan row (hide cleanly on fanless Macs)
            let hasFans = !telemetry.isFanless && !telemetry.fans.isEmpty
            fanSectionWrapper.isHidden = !hasFans
            if hasFans {
                fanModeControl.selectedSegment = hw.fanManualEnabled ? 1 : 0
                fanSliderRow.isHidden = !hw.fanManualEnabled
                if !isDraggingFanSlider {
                    fanSlider.doubleValue = hw.fanManualPercent
                    fanSliderLabel.stringValue = "\(Int(hw.fanManualPercent))%"
                }
                fanSliderLabel.textColor = LittyAccent.control.color(dark: dark)
            }

            // Lid-Closed Awake row
            lidAwakeSwitch.state = hw.lidAwakeEnabled ? .on : .off
            if let idx = Self.lidDurationChoices.firstIndex(where: { $0.seconds == hw.lidAwakeDurationSeconds }) {
                lidDurationPopup.selectItem(at: idx)
            }
            if hw.lidAwakeEnabled {
                lidSubLabel.stringValue = "Stops ≤20% unplugged · ≥42°C batt"
                lidSubLabel.textColor = LittyAccent.caution.color(dark: dark)
            } else {
                let lidText = telemetry.clamshell?.isLidClosed == true ? "Lid closed" : "Runs agents with lid closed"
                lidSubLabel.stringValue = lidText
                lidSubLabel.textColor = .tertiaryLabelColor
            }
        }

        if let msg = hardwareControl?.statusMessage, !msg.isEmpty {
            helperStatusMessageLabel.stringValue = msg
            helperStatusMessageLabel.isHidden = false
        } else {
            helperStatusMessageLabel.isHidden = true
        }

        // 5. Quiet Footer dots
        if let permissions {
            axDot.update(state: permissions.accessibility)
            screenDot.update(state: permissions.screenRecording)
            helperDot.update(state: permissions.privilegedHelper)
        }

        notifyDynamicHeightIfNeeded()
    }

    // MARK: - Telemetry Tile Formatters

    private func updateBatteryTile(telemetry: HardwareTelemetry, hardwareControl: HardwareControlState?) {
        guard let battery = telemetry.battery else {
            batteryTile.update(value: "—", subtitle: "No battery", accent: nil)
            return
        }
        let capped = (hardwareControl?.batteryLimitEnabled == true)
        let limitPct = hardwareControl?.batteryLimitPercent ?? 80
        let watts = battery.batteryPowerWatts
        let shortState: String
        if capped {
            if battery.isCharging && battery.chargePercent < limitPct {
                shortState = String(format: "%+.1fW · ≤%d%%", watts, limitPct)
            } else {
                shortState = String(format: "%.1fW · Cap", abs(watts))
            }
        } else if battery.isCharging {
            shortState = String(format: "%+.1fW · Chg", watts)
        } else if battery.isExternalConnected {
            shortState = String(format: "%.1fW · AC", max(0, battery.systemLoadWatts))
        } else {
            shortState = String(format: "%.1fW · Bat", abs(watts))
        }

        let tip = String(
            format: "Battery %d%% (%@) · %.1f °C · %.1f W system load · Backend: %@",
            battery.chargePercent,
            battery.statusText,
            battery.temperatureC,
            battery.systemLoadWatts,
            telemetry.batteryBackend.displayName
        )
        let accent: LittyAccent? = capped ? .nominal : (battery.temperatureC >= 40 ? .caution : nil)
        batteryTile.update(value: "\(battery.chargePercent)%", subtitle: shortState, accent: accent, tooltip: tip)
    }

    private func updateThermalTile(telemetry: HardwareTelemetry) {
        let cpu = telemetry.thermals.cpuMaxC
        let gpu = telemetry.thermals.gpuMaxC
        let peak = telemetry.thermals.socPeakC ?? cpu ?? gpu

        let heroText = peak.map { String(format: "%.0f°", $0) } ?? "—"
        let subText: String
        if let gpu {
            subText = String(format: "GPU %.0f°", gpu)
        } else if let battTemp = telemetry.battery?.temperatureC {
            subText = String(format: "Batt %.0f°", battTemp)
        } else {
            subText = "SoC Peak"
        }

        let accent: LittyAccent?
        if let peak {
            if peak >= 90 {
                accent = .danger
            } else if peak >= 80 {
                accent = .caution
            } else {
                accent = nil
            }
        } else {
            accent = nil
        }

        let tip = "CPU Peak: \(cpu.map { String(format: "%.1f °C", $0) } ?? "—") · GPU Peak: \(gpu.map { String(format: "%.1f °C", $0) } ?? "—")"
        thermalTile.update(value: heroText, subtitle: subText, accent: accent, tooltip: tip)
    }

    private func updateFanTile(telemetry: HardwareTelemetry, hardwareControl: HardwareControlState?) {
        if telemetry.isFanless {
            fanTile.update(value: "—", subtitle: "Fanless", accent: nil)
            return
        }
        guard !telemetry.fans.isEmpty else {
            fanTile.update(value: "—", subtitle: "No fans", accent: nil)
            return
        }
        let avgRPM = telemetry.fans.map(\.actualRPM).reduce(0, +) / Double(telemetry.fans.count)
        let rpmHero = avgRPM >= 1000
            ? String(format: "%.1fk", avgRPM / 1000.0)
            : String(format: "%.0f", avgRPM)
        let isManual = (hardwareControl?.fanManualEnabled == true) || telemetry.fans.contains(where: \.isManualMode)
        let sub = isManual ? "RPM · Man" : "RPM · Auto"
        let tip = telemetry.fans.map {
            String(format: "Fan %d: %.0f RPM (%.0f–%.0f) · %@", $0.index + 1, $0.actualRPM, $0.minRPM, $0.maxRPM, $0.isManualMode ? "Manual" : "Auto")
        }.joined(separator: "\n")

        fanTile.update(value: rpmHero, subtitle: sub, accent: isManual ? .control : nil, tooltip: tip)
    }

    // MARK: - Section Builders

    private func buildHeaderBar() -> NSView {
        let brandMark = LittyBrandMarkView(size: 16)
        let title = NSTextField(labelWithString: LittyChannel.currentMainBundle.displayName)
        title.font = LittyTheme.headerTitleFont
        title.textColor = .labelColor

        let leftStack = NSStackView(views: [brandMark, title, headerStatusPill])
        leftStack.orientation = .horizontal
        leftStack.alignment = .centerY
        leftStack.spacing = 6

        let settingsBtn = LittyTactileButton(style: .iconButton(symbolName: "gearshape", tooltip: "Settings")) { [weak self] in
            self?.onOpenSettings()
        }
        let quitBtn = LittyTactileButton(style: .iconButton(symbolName: "power", tooltip: "Quit Litty (Reverts all overrides)")) { [weak self] in
            self?.onQuit()
        }

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [leftStack, spacer, settingsBtn, quitBtn])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 5
        return row
    }

    private func buildTelemetryStrip() -> NSView {
        let row = NSStackView(views: [batteryTile, thermalTile, fanTile])
        row.orientation = .horizontal
        row.distribution = .fillEqually
        row.spacing = 6
        return row
    }

    private func buildWorkspaceCard() -> NSView {
        let card = LittyCardView()
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: LittyTheme.cardPadding),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: LittyTheme.cardPadding),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -LittyTheme.cardPadding),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -LittyTheme.cardPadding),
        ])

        // 1. Screenshot header + 3-up tactile tiles
        let shotLabel = NSTextField(labelWithString: "Screenshot")
        shotLabel.font = LittyTheme.rowTitleFont
        let hotkeysLabel = NSTextField(labelWithString: "Hotkeys")
        hotkeysLabel.font = LittyTheme.rowSubFont
        hotkeysLabel.textColor = .tertiaryLabelColor

        screenshotHotkeysSwitch.controlSize = .small
        screenshotHotkeysSwitch.target = self
        screenshotHotkeysSwitch.action = #selector(handleScreenshotHotkeysToggle)

        let shotSpacer = NSView()
        shotSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let shotHeader = NSStackView(views: [shotLabel, shotSpacer, hotkeysLabel, screenshotHotkeysSwitch])
        shotHeader.orientation = .horizontal
        shotHeader.alignment = .centerY
        shotHeader.spacing = 6

        let areaBtn = LittyTactileButton(style: .captureTile(title: "Area", shortcut: "⌘⇧2")) { [weak self] in
            self?.onCaptureScreenshot(.area)
        }
        let screenBtn = LittyTactileButton(style: .captureTile(title: "Screen", shortcut: "⌘⇧1")) { [weak self] in
            self?.onCaptureScreenshot(.fullscreen)
        }
        let winBtn = LittyTactileButton(style: .captureTile(title: "Window", shortcut: "⌘⇧6")) { [weak self] in
            self?.onCaptureScreenshot(.window)
        }
        let shotButtons = NSStackView(views: [areaBtn, screenBtn, winBtn])
        shotButtons.orientation = .horizontal
        shotButtons.distribution = .fillEqually
        shotButtons.spacing = 6

        // 2. Window Tiling row
        let tileLabel = NSTextField(labelWithString: "Window Tiling")
        tileLabel.font = LittyTheme.rowTitleFont

        windowTilingSwitch.controlSize = .small
        windowTilingSwitch.target = self
        windowTilingSwitch.action = #selector(handleWindowTilingToggle)
        grantAXButton.isHidden = true

        let tileSpacer = NSView()
        tileSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let tileRow = NSStackView(views: [tileLabel, tilingKeycap, tileSpacer, grantAXButton, windowTilingSwitch])
        tileRow.orientation = .horizontal
        tileRow.alignment = .centerY
        tileRow.spacing = 6

        // 3. Clean Mode row
        let cleanLabel = NSTextField(labelWithString: "Clean Mode")
        cleanLabel.font = LittyTheme.rowTitleFont
        let cleanSub = NSTextField(labelWithString: "Hold Esc 2.5s")
        cleanSub.font = LittyTheme.rowSubFont
        cleanSub.textColor = .tertiaryLabelColor

        let cleanBtn = LittyTactileButton(style: .compactPill(title: "Start Clean")) { [weak self] in
            self?.onStartCleanMode()
        }
        let cleanSpacer = NSView()
        cleanSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let cleanRow = NSStackView(views: [cleanLabel, cleanSub, cleanSpacer, cleanBtn])
        cleanRow.orientation = .horizontal
        cleanRow.alignment = .centerY
        cleanRow.spacing = 6

        let sep1 = LittyHairlineDivider()
        let sep2 = LittyHairlineDivider()
        for v in [shotHeader, shotButtons, sep1, tileRow, sep2, cleanRow] {
            stack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return card
    }

    private func buildHardwareCard() -> NSView {
        let outer = NSStackView()
        outer.orientation = .vertical
        outer.alignment = .leading
        outer.spacing = 8
        outer.translatesAutoresizingMaskIntoConstraints = false
        hardwareCard.addSubview(outer)

        NSLayoutConstraint.activate([
            outer.topAnchor.constraint(equalTo: hardwareCard.topAnchor, constant: LittyTheme.cardPadding),
            outer.leadingAnchor.constraint(equalTo: hardwareCard.leadingAnchor, constant: LittyTheme.cardPadding),
            outer.trailingAnchor.constraint(equalTo: hardwareCard.trailingAnchor, constant: -LittyTheme.cardPadding),
            outer.bottomAnchor.constraint(equalTo: hardwareCard.bottomAnchor, constant: -LittyTheme.cardPadding),
        ])

        let innerCardTextWidth = LittyTheme.popoverWidth - (LittyTheme.outerPadding + LittyTheme.cardPadding) * 2

        // A. Opt-in Helper View (shown before Helper is enabled)
        helperOptInStack.orientation = .vertical
        helperOptInStack.alignment = .leading
        helperOptInStack.spacing = 6

        helperBannerTitle.font = LittyTheme.rowTitleFont
        helperBannerTitle.lineBreakMode = .byTruncatingTail
        helperBannerTitle.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        helperBannerSub.font = NSFont.systemFont(ofSize: 10.5)
        helperBannerSub.textColor = .secondaryLabelColor
        helperBannerSub.preferredMaxLayoutWidth = innerCardTextWidth
        helperBannerSub.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let optSpacer = NSView()
        optSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let optRow = NSStackView(views: [helperBannerTitle, optSpacer, helperEnableBtn])
        optRow.orientation = .horizontal
        optRow.alignment = .centerY

        helperOptInStack.addArrangedSubview(optRow)
        helperOptInStack.addArrangedSubview(helperBannerSub)
        optRow.widthAnchor.constraint(equalTo: helperOptInStack.widthAnchor).isActive = true
        helperBannerSub.widthAnchor.constraint(equalTo: helperOptInStack.widthAnchor).isActive = true

        // B. Live Hardware Controls (shown once Helper is enabled)
        hardwareControlsStack.orientation = .vertical
        hardwareControlsStack.alignment = .leading
        hardwareControlsStack.spacing = 9

        // B1. Battery Charge Limit
        let capTitle = NSTextField(labelWithString: "Charge Limit")
        capTitle.font = LittyTheme.rowTitleFont
        batterySubLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular)
        batterySubLabel.textColor = .tertiaryLabelColor
        batterySubLabel.lineBreakMode = .byTruncatingTail
        batterySubLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let capText = NSStackView(views: [capTitle, batterySubLabel])
        capText.orientation = .vertical
        capText.alignment = .leading
        capText.spacing = 1
        capText.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        batteryLimitPopup.controlSize = .small
        for pct in Self.batteryLimitChoices {
            batteryLimitPopup.addItem(withTitle: "\(pct)%")
            batteryLimitPopup.lastItem?.tag = pct
        }
        batteryLimitPopup.target = self
        batteryLimitPopup.action = #selector(handleBatteryLimitPopupChanged)

        batteryLimitSwitch.controlSize = .small
        batteryLimitSwitch.target = self
        batteryLimitSwitch.action = #selector(handleBatteryLimitSwitchChanged)

        let capSpacer = NSView()
        capSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let capRow = NSStackView(views: [capText, capSpacer, batteryLimitPopup, batteryLimitSwitch])
        capRow.orientation = .horizontal
        capRow.alignment = .centerY
        capRow.spacing = 6

        // B2. Fan Speed Control (slider collapses cleanly in Auto!)
        fanSectionWrapper.orientation = .vertical
        fanSectionWrapper.alignment = .leading
        fanSectionWrapper.spacing = 7

        let fanSep = LittyHairlineDivider()
        let fanTitle = NSTextField(labelWithString: "Fan Speed")
        fanTitle.font = LittyTheme.rowTitleFont

        fanModeControl.segmentCount = 2
        fanModeControl.setLabel("Auto", forSegment: 0)
        fanModeControl.setLabel("Manual", forSegment: 1)
        fanModeControl.trackingMode = .selectOne
        fanModeControl.controlSize = .small
        fanModeControl.selectedSegment = 0
        fanModeControl.target = self
        fanModeControl.action = #selector(handleFanModeChanged)

        let fanSpacer = NSView()
        fanSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let fanHeaderRow = NSStackView(views: [fanTitle, fanSpacer, fanModeControl])
        fanHeaderRow.orientation = .horizontal
        fanHeaderRow.alignment = .centerY

        fanSlider.minValue = 0
        fanSlider.maxValue = 100
        fanSlider.doubleValue = 40
        fanSlider.isContinuous = true
        fanSlider.controlSize = .small
        fanSlider.target = self
        fanSlider.action = #selector(handleFanSliderChanged)

        fanSliderLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        fanSliderLabel.alignment = .right
        fanSliderLabel.widthAnchor.constraint(equalToConstant: 36).isActive = true

        fanSliderRow.orientation = .horizontal
        fanSliderRow.alignment = .centerY
        fanSliderRow.spacing = 8
        fanSliderRow.addArrangedSubview(fanSlider)
        fanSliderRow.addArrangedSubview(fanSliderLabel)
        fanSliderRow.isHidden = true

        for v in [fanSep, fanHeaderRow, fanSliderRow] {
            fanSectionWrapper.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: fanSectionWrapper.widthAnchor).isActive = true
        }

        // B3. Lid-Closed Keep-Awake
        let lidSep = LittyHairlineDivider()
        let lidTitle = NSTextField(labelWithString: "Lid-Closed Awake")
        lidTitle.font = LittyTheme.rowTitleFont
        lidSubLabel.font = NSFont.systemFont(ofSize: 10, weight: .regular)
        lidSubLabel.textColor = .tertiaryLabelColor
        lidSubLabel.lineBreakMode = .byTruncatingTail
        lidSubLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let lidText = NSStackView(views: [lidTitle, lidSubLabel])
        lidText.orientation = .vertical
        lidText.alignment = .leading
        lidText.spacing = 1
        lidText.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        lidDurationPopup.controlSize = .small
        for item in Self.lidDurationChoices {
            lidDurationPopup.addItem(withTitle: item.title)
            lidDurationPopup.lastItem?.tag = item.seconds
        }
        lidDurationPopup.target = self
        lidDurationPopup.action = #selector(handleLidDurationPopupChanged)

        lidAwakeSwitch.controlSize = .small
        lidAwakeSwitch.target = self
        lidAwakeSwitch.action = #selector(handleLidAwakeSwitchChanged)

        let lidSpacer = NSView()
        lidSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let lidRow = NSStackView(views: [lidText, lidSpacer, lidDurationPopup, lidAwakeSwitch])
        lidRow.orientation = .horizontal
        lidRow.alignment = .centerY
        lidRow.spacing = 6

        for v in [capRow, fanSectionWrapper, lidSep, lidRow] {
            hardwareControlsStack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: hardwareControlsStack.widthAnchor).isActive = true
        }
        hardwareControlsStack.isHidden = true

        // Feedback message (strictly constrained to inner card width so it NEVER stretches popover!)
        helperStatusMessageLabel.font = NSFont.systemFont(ofSize: 10.5)
        helperStatusMessageLabel.textColor = .secondaryLabelColor
        helperStatusMessageLabel.maximumNumberOfLines = 2
        helperStatusMessageLabel.preferredMaxLayoutWidth = innerCardTextWidth
        helperStatusMessageLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        helperStatusMessageLabel.isHidden = true

        for v in [helperOptInStack, hardwareControlsStack, helperStatusMessageLabel] {
            outer.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: outer.widthAnchor).isActive = true
        }

        return hardwareCard
    }

    private func buildFooterBar() -> NSView {
        let perms = NSStackView(views: [axDot, screenDot, helperDot])
        perms.orientation = .horizontal
        perms.alignment = .centerY
        perms.spacing = 10

        let version = NSTextField(labelWithString: LittyChannel.currentMainBundle.isDev ? "v0.1-dev · MIT" : "v0.1 · MIT")
        version.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        version.textColor = .tertiaryLabelColor

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [perms, spacer, version])
        row.orientation = .horizontal
        row.alignment = .centerY
        return row
    }

    private func notifyDynamicHeightIfNeeded() {
        view.layoutSubtreeIfNeeded()
        let contentHeight = mainStack.fittingSize.height + LittyTheme.outerPadding * 2
        let clamped = min(max(ceil(contentHeight), 340), 620)
        if abs(clamped - lastReportedHeight) > 1.0 {
            lastReportedHeight = clamped
            onPreferredHeightChanged?(clamped)
        }
    }

    // MARK: - Actions

    @objc private func handleWindowTilingToggle() {
        onToggleWindowTiling(windowTilingSwitch.state == .on)
    }

    @objc private func handleScreenshotHotkeysToggle() {
        onToggleScreenshotHotkeys(screenshotHotkeysSwitch.state == .on)
    }

    @objc private func handleBatteryLimitSwitchChanged() {
        let limit = batteryLimitPopup.selectedItem?.tag ?? 80
        onToggleBatteryLimit(batteryLimitSwitch.state == .on, limit)
    }

    @objc private func handleBatteryLimitPopupChanged() {
        let limit = batteryLimitPopup.selectedItem?.tag ?? 80
        onToggleBatteryLimit(batteryLimitSwitch.state == .on, limit)
    }

    @objc private func handleFanModeChanged() {
        isDraggingFanSlider = false
        if fanModeControl.selectedSegment == 0 {
            onSetFansAuto()
        } else {
            onSetFansManual(fanSlider.doubleValue, latestFans)
        }
    }

    @objc private func handleFanSliderChanged() {
        guard fanModeControl.selectedSegment == 1 else { return }
        let pct = fanSlider.doubleValue.rounded()
        fanSliderLabel.stringValue = "\(Int(pct))%"

        let eventType = NSApp.currentEvent?.type
        if eventType == .leftMouseDown || eventType == .leftMouseDragged {
            isDraggingFanSlider = true
            return
        }
        isDraggingFanSlider = false
        onSetFansManual(pct, latestFans)
    }

    @objc private func handleLidAwakeSwitchChanged() {
        let duration = lidDurationPopup.selectedItem?.tag ?? 7200
        onToggleLidAwake(lidAwakeSwitch.state == .on, duration)
    }

    @objc private func handleLidDurationPopupChanged() {
        let duration = lidDurationPopup.selectedItem?.tag ?? 7200
        onToggleLidAwake(lidAwakeSwitch.state == .on, duration)
    }
}

private extension BatterySMCBackend {
    var shortLabel: String {
        switch self {
        case .chte: "CHTE"
        case .ch0bCh0c: "CH0B"
        case .readOnlyNativeFallback: "Native"
        }
    }
}
