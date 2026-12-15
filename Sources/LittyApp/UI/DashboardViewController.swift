import AppKit
import LittyCore
import ServiceManagement

/// Pure Apple-native menu bar popover (Option 3 — Design System v2.1).
/// Interactive draggable Battery Cap Bar, Control Center Fan slider + Auto/Max pills,
/// minimal Lid-Closed Awake duration pill, separated Capture & Workspace groups,
/// and zero routine layout shifts.
final class DashboardViewController: NSViewController {
    private let onToggleWindowTiling: (Bool) -> Void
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
    private var latestChargePercent: Int?
    private var currentBatteryLimitPercent: Int = 80
    private var currentLidDurationSeconds: Int = 7200
    private let mainStack = NSStackView()
    private var lastReportedHeight: CGFloat = 0

    // 1. Battery Block (Interactive Cap Bar — zero dropdown!)
    private let batteryInfoBtn = LittyInfoButton(tooltip: "Battery telemetry")
    private let batteryValueLabel = NSTextField(labelWithString: "—")
    private let batteryLimitSwitch = NSSwitch()
    private let batteryBar = LittyBatteryBarView()

    // 2. Fans & Thermal Block (Auto + Max + Control Center Capsule Slider)
    private let fansSection = NSStackView()
    private let thermalValueLabel = NSTextField(labelWithString: "—")
    private let fansInfoBtn = LittyInfoButton(tooltip: "Thermals & fans")
    private lazy var fanAutoButton = LittyTactileButton(style: .accentPill(title: "Auto", accent: .control)) { [weak self] in
        self?.onSetFansAuto()
    }
    private lazy var fanMaxButton = LittyTactileButton(style: .accentPill(title: "Max", accent: .control)) { [weak self] in
        guard let self else { return }
        self.onSetFansManual(100.0, self.latestFans)
    }
    private let fanCapsuleSlider = LittyCapsuleSlider()

    // 3. Lid-Closed Awake / Opt-in Helper
    private let lidAwakeRow = NSStackView()
    private let lidIconView = NSImageView()
    private let lidInfoBtn = LittyInfoButton(
        tooltip: "Keeps Mac awake with lid closed.\nAuto-off at ≤20% unplugged, ≥42°C battery, or ≥95°C SoC.\nReverts immediately on quit or within 15s if Litty crashes."
    )
    private lazy var lidDurationPill = LittyDurationPillButton(
        options: [
            .init(title: "1h", value: 3600),
            .init(title: "2h", value: 7200),
            .init(title: "4h", value: 14400),
            .init(title: "∞", value: 0),
        ],
        initialValue: 7200
    ) { [weak self] seconds in
        guard let self else { return }
        self.currentLidDurationSeconds = seconds
        self.onToggleLidAwake(self.lidAwakeSwitch.state == .on, seconds)
    }
    private let lidAwakeSwitch = NSSwitch()

    private let helperOptInRow = NSStackView()
    private let helperOptInLabel = NSTextField(labelWithString: "Hardware Helper")
    private let helperOptInInfo = LittyInfoButton(
        tooltip: "Opt-in root helper unlocking Battery Charge Limit, Fan Control, and Lid-Closed Awake.\nAuto-reverts all overrides on quit or crash. Provided as-is (MIT)."
    )
    private lazy var helperEnableBtn = LittyTactileButton(style: .compactPill(title: "Enable")) { [weak self] in
        self?.onEnableHelper()
    }

    // Strictly error / safety cutoff messages only (zero routine layout shift)
    private let helperStatusMessageLabel = NSTextField(wrappingLabelWithString: "")

    // 4. Capture Group (Screenshot + Apple Vision OCR)
    private lazy var areaRow = LittyMenuRowButton(symbolName: "crop", title: "Capture Area", trailing: "⌘ ⇧ 2") { [weak self] in
        self?.onCaptureScreenshot(.area)
    }
    private lazy var screenRow = LittyMenuRowButton(symbolName: "macwindow.on.rectangle", title: "Capture Screen", trailing: "⌘ ⇧ 1") { [weak self] in
        self?.onCaptureScreenshot(.fullscreen)
    }
    private lazy var ocrRow = LittyMenuRowButton(symbolName: "text.viewfinder", title: "Capture Text", trailing: "⌃ ⌥ ⌘ O") { [weak self] in
        self?.onCaptureScreenshot(.ocr)
    }

    // 5. Workspace Utilities Group (Clean Mode + Window Tiling)
    private lazy var cleanRow = LittyMenuRowButton(symbolName: "sparkles", title: "Clean Mode", trailing: "Lock") { [weak self] in
        self?.onStartCleanMode()
    }
    private let tilingIconView = NSImageView()
    private let tilingShortcutLabel = NSTextField(labelWithString: "⌃ ⌥")
    private let windowTilingSwitch = NSSwitch()
    private lazy var grantAXButton = LittyTactileButton(style: .compactPill(title: "Grant AX")) { [weak self] in
        self?.onOpenAccessibilitySettings()
    }

    init(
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
        self.onToggleWindowTiling = onToggleWindowTiling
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
        let contentWidth = LittyTheme.popoverWidth - LittyTheme.outerPadding * 2
        let root = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: LittyTheme.popoverWidth, height: 376))
        root.material = .popover
        root.blendingMode = .behindWindow
        root.state = .active

        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 9
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(mainStack)

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: root.topAnchor, constant: 13),
            mainStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: LittyTheme.outerPadding),
            mainStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -LittyTheme.outerPadding),
            mainStack.widthAnchor.constraint(equalToConstant: contentWidth),
            mainStack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -11),
        ])

        let batteryBlock = buildBatteryBlock()
        let sep1 = LittyHairlineDivider()
        let fansBlock = buildFansBlock()
        let sep2 = LittyHairlineDivider()
        let powerBlock = buildPowerAndHelperBlock(maxWidth: contentWidth)
        let sep3 = LittyHairlineDivider()
        let captureGroup = buildCaptureGroup()
        let sep4 = LittyHairlineDivider()
        let utilitiesGroup = buildUtilitiesGroup()
        let sep5 = LittyHairlineDivider()
        let footerRow = buildFooterRow()

        let orderedViews: [NSView] = [
            batteryBlock, sep1,
            fansBlock, sep2,
            powerBlock, sep3,
            captureGroup, sep4,
            utilitiesGroup, sep5,
            footerRow,
        ]
        for v in orderedViews {
            mainStack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true
        }

        // Tight macOS native menu spacing around action groups & footer
        mainStack.setCustomSpacing(6, after: sep3)
        mainStack.setCustomSpacing(6, after: captureGroup)
        mainStack.setCustomSpacing(6, after: sep4)
        mainStack.setCustomSpacing(6, after: utilitiesGroup)
        mainStack.setCustomSpacing(6, after: sep5)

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
        latestChargePercent = telemetry.battery?.chargePercent
        let dark = LittyTheme.isDark(view.effectiveAppearance)
        let helperEnabled = (hardwareControl?.helperStatus == .enabled)
        let canLimitBattery = helperEnabled && telemetry.batteryBackend != .readOnlyNativeFallback

        // 1. Battery Block (Interactive Cap Bar)
        let limitEnabled = (hardwareControl?.batteryLimitEnabled == true)
        if let hwLimit = hardwareControl?.batteryLimitPercent, !batteryBar.isDragging {
            currentBatteryLimitPercent = hwLimit
        }
        batteryBar.update(
            chargePercent: telemetry.battery?.chargePercent,
            limitPercent: currentBatteryLimitPercent,
            isLimitActive: limitEnabled,
            interactive: canLimitBattery
        )

        if !batteryBar.isDragging {
            updateBatteryReadout(
                battery: telemetry.battery,
                limitEnabled: limitEnabled,
                limitPercent: currentBatteryLimitPercent,
                dark: dark
            )
        }

        if let b = telemetry.battery {
            let healthStr = b.healthPercent.map { String(format: "%.1f%% health", $0) } ?? "Health —"
            let dragHint = canLimitBattery ? "\nDrag bar to set Charge Limit (60–90%)." : ""
            batteryInfoBtn.update(
                tooltip: "\(b.statusText) · \(healthStr) · \(b.cycleCount) cycles\nBattery temp: \(String(format: "%.1f °C", b.temperatureC)) · Load: \(String(format: "%.1f W", b.systemLoadWatts))\nSMC Backend: \(telemetry.batteryBackend.displayName)\(dragHint)"
            )
        }

        batteryLimitSwitch.isHidden = !helperEnabled
        batteryLimitSwitch.isEnabled = canLimitBattery
        if !batteryBar.isDragging {
            batteryLimitSwitch.state = limitEnabled ? .on : .off
        }

        // 2. Fans & Thermals Block (Auto + Max + Control Center Capsule)
        let cpu = telemetry.thermals.cpuMaxC
        let gpu = telemetry.thermals.gpuMaxC
        let peak = telemetry.thermals.socPeakC ?? cpu ?? gpu
        thermalValueLabel.stringValue = peak.map { String(format: "%.0f°", $0) } ?? "—"
        if let peak, peak >= 90 {
            thermalValueLabel.textColor = LittyAccent.danger.color(dark: dark)
        } else if let peak, peak >= 80 {
            thermalValueLabel.textColor = LittyAccent.caution.color(dark: dark)
        } else {
            thermalValueLabel.textColor = .secondaryLabelColor
        }

        let fanLines = telemetry.fans.map {
            String(format: "Fan %d: %.0f RPM (%.0f–%.0f) · %@", $0.index + 1, $0.actualRPM, $0.minRPM, $0.maxRPM, $0.isManualMode ? "Manual" : "Auto")
        }.joined(separator: "\n")
        let thermLine = "CPU Peak: \(cpu.map { String(format: "%.1f °C", $0) } ?? "—") · GPU Peak: \(gpu.map { String(format: "%.1f °C", $0) } ?? "—")"
        fansInfoBtn.update(tooltip: fanLines.isEmpty ? thermLine : "\(thermLine)\n\(fanLines)\nManual fans auto-revert at ≥95°C or 10s crash.")

        let hasFans = !telemetry.isFanless && !telemetry.fans.isEmpty
        fanCapsuleSlider.isHidden = !hasFans
        fanAutoButton.isHidden = !(helperEnabled && hasFans)
        fanMaxButton.isHidden = !(helperEnabled && hasFans)
        if hasFans {
            let isManual = (hardwareControl?.fanManualEnabled == true)
            let manualPct = hardwareControl?.fanManualPercent ?? 0
            fanAutoButton.isHighlightedState = !isManual
            fanMaxButton.isHighlightedState = isManual && manualPct >= 99.0

            let avgRPM = telemetry.fans.map(\.actualRPM).reduce(0, +) / Double(telemetry.fans.count)
            let rpmStr = avgRPM >= 1000 ? String(format: "%.1fk RPM", avgRPM / 1000.0) : "\(Int(avgRPM)) RPM"
            let sliderPct: Double
            let label: String
            if isManual {
                sliderPct = manualPct
                label = "\(rpmStr) · \(Int(manualPct))%"
            } else {
                let avgMax = telemetry.fans.map(\.maxRPM).reduce(0, +) / Double(telemetry.fans.count)
                sliderPct = avgMax > 0 ? min(max((avgRPM / avgMax) * 100.0, 0), 100) : 0
                label = avgRPM < 10 ? "0 RPM · Idle" : rpmStr
            }
            fanCapsuleSlider.update(percent: sliderPct, isManual: isManual, label: label)
            fanCapsuleSlider.onCommitPercent = helperEnabled
                ? { [weak self] pct in
                    guard let self else { return }
                    self.onSetFansManual(pct, self.latestFans)
                }
                : nil
        }

        // 3. Lid-Closed Awake OR Helper Opt-In
        lidAwakeRow.isHidden = !helperEnabled
        helperOptInRow.isHidden = helperEnabled

        if helperEnabled, let hw = hardwareControl {
            lidAwakeSwitch.state = hw.lidAwakeEnabled ? .on : .off
            currentLidDurationSeconds = hw.lidAwakeDurationSeconds
            lidDurationPill.select(value: hw.lidAwakeDurationSeconds)
            lidIconView.contentTintColor = hw.lidAwakeEnabled ? LittyAccent.caution.color(dark: dark) : .secondaryLabelColor
            lidInfoBtn.update(
                tooltip: "Keeps Mac awake with lid closed.\nAuto-off at ≤20% unplugged, ≥42°C battery, or ≥95°C SoC.\nReverts immediately on quit or within 15s if Litty crashes.",
                accent: hw.lidAwakeEnabled ? .caution : nil
            )
        } else if hardwareControl?.helperStatus == .requiresApproval {
            helperOptInLabel.stringValue = "Approve in Login Items"
            helperEnableBtn.titleText = "Open"
        } else {
            helperOptInLabel.stringValue = "Hardware Helper"
            helperEnableBtn.titleText = "Enable"
        }

        if let msg = hardwareControl?.statusMessage, !msg.isEmpty {
            helperStatusMessageLabel.stringValue = msg
            helperStatusMessageLabel.isHidden = false
        } else {
            helperStatusMessageLabel.isHidden = true
        }

        // 4. Capture Group
        for row in [areaRow, screenRow, ocrRow] {
            row.setShortcutDimmed(!screenshotHotkeysEnabled)
        }

        // 5. Workspace Utilities Group
        windowTilingSwitch.state = windowTilingEnabled ? .on : .off
        let needsAX = windowTilingEnabled && !windowTilingActive
        grantAXButton.isHidden = !needsAX
        tilingShortcutLabel.isHidden = needsAX
        tilingIconView.contentTintColor = windowTilingActive ? LittyAccent.control.color(dark: dark) : .secondaryLabelColor

        notifyDynamicHeightIfNeeded()
    }

    private func updateBatteryReadout(
        battery: BatterySnapshot?,
        limitEnabled: Bool,
        limitPercent: Int,
        dark: Bool
    ) {
        if let b = battery {
            let watts = b.batteryPowerWatts
            let powerText: String
            if limitEnabled {
                if !b.isCharging || b.chargePercent >= limitPercent {
                    powerText = "Cap \(limitPercent)%"
                } else {
                    powerText = "≤\(limitPercent)%"
                }
            } else if b.isCharging {
                powerText = String(format: "%+.1fW", watts)
            } else if b.isExternalConnected {
                powerText = String(format: "%.1fW AC", max(0, b.systemLoadWatts))
            } else {
                powerText = String(format: "%.1fW", abs(watts))
            }
            batteryValueLabel.stringValue = "\(b.chargePercent)% · \(powerText)"
            batteryValueLabel.textColor = limitEnabled
                ? LittyAccent.nominal.color(dark: dark)
                : (b.chargePercent <= 20 && !b.isExternalConnected ? LittyAccent.caution.color(dark: dark) : .labelColor)
        } else {
            batteryValueLabel.stringValue = "—"
            batteryValueLabel.textColor = .secondaryLabelColor
        }
    }

    // MARK: - Block Builders

    private func buildBatteryBlock() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6

        let title = NSTextField(labelWithString: "Battery")
        title.font = LittyTheme.blockTitleFont
        title.textColor = .labelColor

        batteryValueLabel.font = LittyTheme.monoValueFont
        batteryValueLabel.alignment = .right
        batteryValueLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        batteryLimitSwitch.controlSize = .small
        batteryLimitSwitch.target = self
        batteryLimitSwitch.action = #selector(handleBatteryLimitToggle)

        batteryBar.onPreviewLimit = { [weak self] previewPct in
            guard let self else { return }
            self.currentBatteryLimitPercent = previewPct
            self.batteryLimitSwitch.state = .on
            let dark = LittyTheme.isDark(self.view.effectiveAppearance)
            let chargeStr = self.latestChargePercent.map { "\($0)%" } ?? "—"
            self.batteryValueLabel.stringValue = "\(chargeStr) · Cap \(previewPct)%"
            self.batteryValueLabel.textColor = LittyAccent.nominal.color(dark: dark)
        }
        batteryBar.onCommitLimit = { [weak self] committedPct in
            guard let self else { return }
            self.currentBatteryLimitPercent = committedPct
            self.batteryLimitSwitch.state = .on
            self.onToggleBatteryLimit(true, committedPct)
        }

        let topSpacer = NSView()
        topSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let headerRow = NSStackView(views: [title, batteryInfoBtn, topSpacer, batteryValueLabel, batteryLimitSwitch])
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.spacing = 6

        for v in [headerRow, batteryBar] {
            stack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return stack
    }

    private func buildFansBlock() -> NSView {
        fansSection.orientation = .vertical
        fansSection.alignment = .leading
        fansSection.spacing = 7

        let title = NSTextField(labelWithString: "Fans")
        title.font = LittyTheme.blockTitleFont
        title.textColor = .labelColor

        thermalValueLabel.font = LittyTheme.monoValueFont
        thermalValueLabel.textColor = .secondaryLabelColor

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let headerRow = NSStackView(views: [title, thermalValueLabel, fansInfoBtn, spacer, fanAutoButton, fanMaxButton])
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.spacing = 5

        for v in [headerRow, fanCapsuleSlider] {
            fansSection.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: fansSection.widthAnchor).isActive = true
        }
        return fansSection
    }

    private func buildPowerAndHelperBlock(maxWidth: CGFloat) -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6

        // Lid-Closed Awake row
        let moonCfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        lidIconView.image = NSImage(systemSymbolName: "moon.fill", accessibilityDescription: "Lid-Closed Awake")?
            .withSymbolConfiguration(moonCfg)
        lidIconView.contentTintColor = .secondaryLabelColor
        lidIconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            lidIconView.widthAnchor.constraint(equalToConstant: 15),
            lidIconView.heightAnchor.constraint(equalToConstant: 15),
        ])

        let lidLabel = NSTextField(labelWithString: "Lid-Closed Awake")
        lidLabel.font = LittyTheme.rowTitleMediumFont
        lidLabel.textColor = .labelColor

        lidAwakeSwitch.controlSize = .small
        lidAwakeSwitch.target = self
        lidAwakeSwitch.action = #selector(handleLidAwakeToggle)

        let lidSpacer = NSView()
        lidSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        lidAwakeRow.orientation = .horizontal
        lidAwakeRow.alignment = .centerY
        lidAwakeRow.spacing = 5
        lidAwakeRow.addArrangedSubview(lidIconView)
        lidAwakeRow.addArrangedSubview(lidLabel)
        lidAwakeRow.addArrangedSubview(lidInfoBtn)
        lidAwakeRow.addArrangedSubview(lidSpacer)
        lidAwakeRow.addArrangedSubview(lidDurationPill)
        lidAwakeRow.addArrangedSubview(lidAwakeSwitch)

        // Opt-in Helper row
        helperOptInLabel.font = LittyTheme.rowTitleMediumFont
        helperOptInLabel.textColor = .labelColor
        let optSpacer = NSView()
        optSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        helperOptInRow.orientation = .horizontal
        helperOptInRow.alignment = .centerY
        helperOptInRow.spacing = 5
        helperOptInRow.addArrangedSubview(helperOptInLabel)
        helperOptInRow.addArrangedSubview(helperOptInInfo)
        helperOptInRow.addArrangedSubview(optSpacer)
        helperOptInRow.addArrangedSubview(helperEnableBtn)

        // Error-only wrapping label (hidden during all normal interactions -> zero layout shift)
        helperStatusMessageLabel.font = NSFont.systemFont(ofSize: 10.5)
        helperStatusMessageLabel.textColor = .systemOrange
        helperStatusMessageLabel.maximumNumberOfLines = 2
        helperStatusMessageLabel.preferredMaxLayoutWidth = maxWidth
        helperStatusMessageLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        helperStatusMessageLabel.isHidden = true

        for v in [lidAwakeRow, helperOptInRow, helperStatusMessageLabel] {
            stack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return stack
    }

    private func buildCaptureGroup() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        for v in [areaRow, screenRow, ocrRow] {
            stack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return stack
    }

    private func buildUtilitiesGroup() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2

        let tileCfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        tilingIconView.image = NSImage(systemSymbolName: "rectangle.split.2x2", accessibilityDescription: "Window Tiling")?
            .withSymbolConfiguration(tileCfg)
        tilingIconView.contentTintColor = .secondaryLabelColor
        tilingIconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            tilingIconView.widthAnchor.constraint(equalToConstant: 16),
            tilingIconView.heightAnchor.constraint(equalToConstant: 16),
        ])

        let tilingTitle = NSTextField(labelWithString: "Window Tiling")
        tilingTitle.font = LittyTheme.rowTitleFont
        tilingTitle.textColor = .labelColor

        tilingShortcutLabel.font = LittyTheme.shortcutFont
        tilingShortcutLabel.textColor = .tertiaryLabelColor

        windowTilingSwitch.controlSize = .small
        windowTilingSwitch.target = self
        windowTilingSwitch.action = #selector(handleWindowTilingToggle)
        grantAXButton.isHidden = true

        let tileSpacer = NSView()
        tileSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let tileInner = NSStackView(views: [tilingIconView, tilingTitle, tileSpacer, tilingShortcutLabel, grantAXButton, windowTilingSwitch])
        tileInner.orientation = .horizontal
        tileInner.alignment = .centerY
        tileInner.spacing = 7
        tileInner.translatesAutoresizingMaskIntoConstraints = false

        let tileContainer = NSView()
        tileContainer.translatesAutoresizingMaskIntoConstraints = false
        tileContainer.addSubview(tileInner)
        NSLayoutConstraint.activate([
            tileContainer.heightAnchor.constraint(equalToConstant: 26),
            tileInner.leadingAnchor.constraint(equalTo: tileContainer.leadingAnchor, constant: 6),
            tileInner.trailingAnchor.constraint(equalTo: tileContainer.trailingAnchor, constant: -4),
            tileInner.centerYAnchor.constraint(equalTo: tileContainer.centerYAnchor),
        ])

        for v in [cleanRow, tileContainer] {
            stack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return stack
    }

    private func buildFooterRow() -> NSView {
        let settingsBtn = LittyTactileButton(style: .plainText(title: "Settings…")) { [weak self] in
            self?.onOpenSettings()
        }
        let quitTitle = LittyChannel.currentMainBundle.isDev ? "Quit Litty Dev" : "Quit Litty"
        let quitBtn = LittyTactileButton(style: .plainText(title: quitTitle)) { [weak self] in
            self?.onQuit()
        }
        quitBtn.toolTip = "Quit and revert all hardware overrides"

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [settingsBtn, spacer, quitBtn])
        row.orientation = .horizontal
        row.alignment = .centerY
        return row
    }

    private func notifyDynamicHeightIfNeeded() {
        view.layoutSubtreeIfNeeded()
        let contentHeight = mainStack.fittingSize.height + 24
        let clamped = min(max(ceil(contentHeight), 250), 500)
        if abs(clamped - lastReportedHeight) > 1.0 {
            lastReportedHeight = clamped
            onPreferredHeightChanged?(clamped)
        }
    }

    // MARK: - Actions

    @objc private func handleWindowTilingToggle() {
        onToggleWindowTiling(windowTilingSwitch.state == .on)
    }

    @objc private func handleBatteryLimitToggle() {
        onToggleBatteryLimit(batteryLimitSwitch.state == .on, currentBatteryLimitPercent)
    }

    @objc private func handleLidAwakeToggle() {
        onToggleLidAwake(lidAwakeSwitch.state == .on, currentLidDurationSeconds)
    }
}
