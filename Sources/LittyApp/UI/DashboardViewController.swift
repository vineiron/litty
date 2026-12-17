import AppKit
import LittyCore
import ServiceManagement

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
    private let onOpenUpdate: () -> Void
    private let onQuit: () -> Void

    var onPreferredHeightChanged: ((CGFloat) -> Void)?

    private var latestFans: [FanSnapshot] = []
    private var latestBattery: BatterySnapshot?
    private var currentBatteryLimitPercent: Int = 80
    private var currentLidDurationSeconds: Int = 3600
    private let mainStack = NSStackView()
    private var lastReportedHeight: CGFloat = 0

    private let batteryInfoBtn = LittyInfoButton(tooltip: "Battery telemetry")
    private let batteryLimitSwitch = LittySwitch()
    private let batteryHeroLabel = NSTextField(labelWithString: "—")
    private let batterySubLabel = NSTextField(labelWithString: "")
    private let batterySlider = LittyHairlineSlider(mode: .batteryCap)

    private let fansTitleLabel = NSTextField(labelWithString: "Fans")
    private let fansInfoBtn = LittyInfoButton(tooltip: "Thermals & fans")
    private lazy var fanModeControl = LittyModeSegmentControl(firstTitle: "Auto", secondTitle: "Max") { [weak self] selection in
        guard let self else { return }
        switch selection {
        case .first:
            self.onSetFansAuto()
        case .second:
            self.onSetFansManual(100.0, self.latestFans)
        }
    }
    private let fanHeroLabel = NSTextField(labelWithString: "0")
    private let fanUnitLabel = NSTextField(labelWithString: "RPM")
    private let fanTempLabel = NSTextField(labelWithString: "")
    private let fanSlider = LittyHairlineSlider(mode: .fanSpeed)

    private let lidAwakeRowContainer = NSView()
    private let lidTitleLabel = NSTextField(labelWithString: "Lid-Closed Awake")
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
        initialValue: 3600
    ) { [weak self] seconds in
        guard let self else { return }
        self.currentLidDurationSeconds = seconds
        self.onToggleLidAwake(self.lidAwakeSwitch.isOn, seconds)
    }
    private let lidAwakeSwitch = LittySwitch()

    private let helperOptInCard = LittyCardView(cornerRadius: 10)
    private let helperOptInLabel = NSTextField(labelWithString: "Hardware Helper")
    private let helperOptInInfo = LittyInfoButton(
        tooltip: "Opt-in root helper unlocking Battery Charge Limit, Fan Control, and Lid-Closed Awake.\nAuto-reverts all overrides on quit or crash. Provided as-is (MIT)."
    )
    private lazy var helperEnableBtn = LittyTactileButton(style: .compactPill(title: "Enable")) { [weak self] in
        self?.onEnableHelper()
    }

    private let helperStatusMessageLabel = NSTextField(wrappingLabelWithString: "")

    private let captureHotkeysSwitch = LittySwitch()
    private lazy var areaTile = LittyCaptureTileButton(title: "Area", shortcut: "⌘ ⇧ 2") { [weak self] in
        self?.onCaptureScreenshot(.area)
    }
    private lazy var screenTile = LittyCaptureTileButton(title: "Screen", shortcut: "⌘ ⇧ 1") { [weak self] in
        self?.onCaptureScreenshot(.fullscreen)
    }
    private lazy var ocrTile = LittyCaptureTileButton(title: "Text", shortcut: "⌃ ⌥ ⌘ O") { [weak self] in
        self?.onCaptureScreenshot(.ocr)
    }

    private let tilingShortcutLabel = NSTextField(labelWithString: "⌃ ⌥")
    private lazy var grantAXButton = LittyTactileButton(style: .compactPill(title: "Grant AX")) { [weak self] in
        self?.onOpenAccessibilitySettings()
    }
    private let windowTilingSwitch = LittySwitch()

    private lazy var cleanRow = LittyGhostActionRow(title: "Clean Mode", trailing: "Start →") { [weak self] in
        self?.onStartCleanMode()
    }
    private lazy var updateBadgeButton = LittyTactileButton(style: .plainText(title: "", accent: .caution)) { [weak self] in
        self?.onOpenUpdate()
    }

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
        onOpenUpdate: @escaping () -> Void,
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
        self.onOpenUpdate = onOpenUpdate
        self.onQuit = onQuit
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func loadView() {
        let contentWidth = LittyTheme.popoverWidth - LittyTheme.outerPadding * 2
        let root = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: LittyTheme.popoverWidth, height: 396))
        root.material = .popover
        root.blendingMode = .behindWindow
        root.state = .active

        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 12
        mainStack.clipsToBounds = false
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(mainStack)

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            mainStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: LittyTheme.outerPadding),
            mainStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -LittyTheme.outerPadding),
            mainStack.widthAnchor.constraint(equalToConstant: contentWidth),
            mainStack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -14),
        ])

        let hardwareHero = buildHardwareHero(contentWidth: contentWidth)
        let sepHeroAwake = LittyHairlineDivider()
        let awakeSection = buildAwakeAndHelperSection(maxWidth: contentWidth)
        let sepHardwareTools = LittyHairlineDivider()
        let captureSection = buildCaptureSection()
        let sepCaptureTiling = LittyHairlineDivider()
        let tilingRow = buildWindowTilingRow()
        let sepTilingClean = LittyHairlineDivider()
        let cleanRowWrapper = buildBleedWrapper(for: cleanRow)
        let sepFooter = LittyHairlineDivider()
        let footerRow = buildFooterRow()

        let ordered: [NSView] = [
            hardwareHero,
            sepHeroAwake,
            awakeSection,
            sepHardwareTools,
            captureSection,
            sepCaptureTiling,
            tilingRow,
            sepTilingClean,
            cleanRowWrapper,
            sepFooter,
            footerRow,
        ]

        for v in ordered {
            mainStack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true
        }

        mainStack.setCustomSpacing(12, after: hardwareHero)
        mainStack.setCustomSpacing(10, after: sepHeroAwake)
        mainStack.setCustomSpacing(10, after: awakeSection)
        mainStack.setCustomSpacing(12, after: sepHardwareTools)
        mainStack.setCustomSpacing(10, after: captureSection)
        mainStack.setCustomSpacing(9, after: sepCaptureTiling)
        mainStack.setCustomSpacing(9, after: tilingRow)
        mainStack.setCustomSpacing(5, after: sepTilingClean)
        mainStack.setCustomSpacing(5, after: cleanRowWrapper)
        mainStack.setCustomSpacing(8, after: sepFooter)

        self.view = root
    }

    func update(
        telemetry: HardwareTelemetry,
        permissions: PermissionSnapshot?,
        windowTilingEnabled: Bool,
        windowTilingActive: Bool,
        screenshotHotkeysEnabled: Bool,
        hardwareControl: HardwareControlState?,
        availableUpdateVersion: String? = nil
    ) {
        latestFans = telemetry.fans
        latestBattery = telemetry.battery
        let dark = LittyTheme.isDark(view.effectiveAppearance)
        let helperEnabled = (hardwareControl?.helperStatus == .enabled)
        let canLimitBattery = helperEnabled && telemetry.batteryBackend != .readOnlyNativeFallback

        let limitEnabled = (hardwareControl?.batteryLimitEnabled == true)
        if let hwLimit = hardwareControl?.batteryLimitPercent, !batterySlider.isDragging {
            currentBatteryLimitPercent = hwLimit
        }

        if let b = telemetry.battery {
            batteryHeroLabel.attributedStringValue = makeHeroPercent(b.chargePercent)
            if !batterySlider.isDragging {
                batterySubLabel.stringValue = formatBatterySub(
                    battery: b,
                    limitEnabled: limitEnabled,
                    limitPercent: currentBatteryLimitPercent
                )
            }
            let healthStr = b.healthPercent.map { String(format: "%.1f%% health", $0) } ?? "Health —"
            let dragHint = canLimitBattery ? "\nDrag slider to set Charge Limit (60–90%)." : ""
            batteryInfoBtn.update(
                tooltip: "\(b.statusText) · \(healthStr) · \(b.cycleCount) cycles\nBattery temp: \(String(format: "%.1f °C", b.temperatureC)) · Load: \(String(format: "%.1f W", b.systemLoadWatts))\nSMC Backend: \(telemetry.batteryBackend.displayName)\(dragHint)"
            )
            batterySlider.update(
                fillFraction: CGFloat(b.chargePercent) / 100.0,
                thumbFraction: CGFloat(currentBatteryLimitPercent) / 100.0,
                isActive: limitEnabled,
                interactive: canLimitBattery
            )
        } else {
            batteryHeroLabel.stringValue = "—"
            batterySubLabel.stringValue = ""
            batterySlider.update(fillFraction: 0, thumbFraction: 0.8, isActive: false, interactive: false)
        }

        batteryLimitSwitch.isHidden = !helperEnabled
        batteryLimitSwitch.isEnabled = canLimitBattery
        if !batterySlider.isDragging {
            batteryLimitSwitch.setOn(limitEnabled, animated: false)
        }

        let cpu = telemetry.thermals.cpuMaxC
        let gpu = telemetry.thermals.gpuMaxC
        let peak = telemetry.thermals.socPeakC ?? cpu ?? gpu
        let tempStr = peak.map { String(format: "%.0f°", $0) } ?? "—"
        let hasFans = !telemetry.isFanless && !telemetry.fans.isEmpty
        fansTitleLabel.stringValue = hasFans ? "Fans" : "Thermals"
        fansTitleLabel.textColor = .secondaryLabelColor

        let fanLines = telemetry.fans.map {
            String(format: "Fan %d: %.0f RPM (%.0f–%.0f) · %@", $0.index + 1, $0.actualRPM, $0.minRPM, $0.maxRPM, $0.isManualMode ? "Manual" : "Auto")
        }.joined(separator: "\n")
        let thermLine = "CPU Peak: \(cpu.map { String(format: "%.1f °C", $0) } ?? "—") · GPU Peak: \(gpu.map { String(format: "%.1f °C", $0) } ?? "—")"
        fansInfoBtn.update(tooltip: fanLines.isEmpty ? thermLine : "\(thermLine)\n\(fanLines)\nManual fans auto-revert at ≥95°C or 10s crash.")

        fanSlider.isHidden = !hasFans
        fanModeControl.isHidden = !(helperEnabled && hasFans)
        fanTempLabel.isHidden = !hasFans || peak == nil

        if hasFans {
            let isManual = (hardwareControl?.fanManualEnabled == true)
            let manualPct = hardwareControl?.fanManualPercent ?? 0
            if !isManual {
                fanModeControl.selection = .first
            } else if manualPct >= 99.0 {
                fanModeControl.selection = .second
            } else {
                fanModeControl.selection = nil
            }

            let avgRPM = telemetry.fans.map(\.actualRPM).reduce(0, +) / Double(telemetry.fans.count)
            let safeRPM = avgRPM.isFinite ? max(0, Int(avgRPM.rounded())) : 0
            if !fanSlider.isDragging {
                fanHeroLabel.stringValue = "\(safeRPM)"
                fanUnitLabel.stringValue = "RPM"
            }

            fanTempLabel.stringValue = tempStr
            if let peak, peak >= 90 {
                fanTempLabel.textColor = LittyAccent.danger.color(dark: dark)
            } else if let peak, peak >= 80 {
                fanTempLabel.textColor = LittyAccent.caution.color(dark: dark)
            } else {
                fanTempLabel.textColor = .tertiaryLabelColor
            }

            let avgMax = telemetry.fans.map(\.maxRPM).reduce(0, +) / Double(telemetry.fans.count)
            let sliderFrac: CGFloat
            if isManual {
                sliderFrac = CGFloat(min(max(manualPct / 100.0, 0), 1))
            } else {
                sliderFrac = avgMax > 0 ? CGFloat(min(max(avgRPM / avgMax, 0), 1)) : 0
            }
            fanSlider.update(
                fillFraction: sliderFrac,
                thumbFraction: sliderFrac,
                isActive: isManual,
                interactive: helperEnabled
            )
        } else {
            fanHeroLabel.stringValue = tempStr
            fanUnitLabel.stringValue = "SoC"
        }

        lidAwakeRowContainer.isHidden = !helperEnabled
        helperOptInCard.isHidden = helperEnabled

        if helperEnabled, let hw = hardwareControl {
            lidAwakeSwitch.setOn(hw.lidAwakeEnabled, animated: false)
            currentLidDurationSeconds = hw.lidAwakeDurationSeconds
            lidTitleLabel.textColor = hw.lidAwakeEnabled
                ? LittyAccent.caution.color(dark: dark)
                : .labelColor

            let durationText = formatAwakeDuration(
                enabled: hw.lidAwakeEnabled,
                selectedSeconds: hw.lidAwakeDurationSeconds,
                remainingSeconds: hw.lidAwakeRemainingSeconds
            )
            lidDurationPill.setDisplay(
                text: durationText,
                selectedValue: hw.lidAwakeDurationSeconds,
                accent: hw.lidAwakeEnabled ? .caution : nil
            )
            lidInfoBtn.update(
                tooltip: "Keeps Mac awake with lid closed.\nAuto-off at ≤20% unplugged, ≥42°C battery, or ≥95°C SoC.\nReverts immediately on quit or within 15s if Litty crashes.",
                accent: nil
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

        captureHotkeysSwitch.setOn(screenshotHotkeysEnabled, animated: false)
        for tile in [areaTile, screenTile, ocrTile] {
            tile.setShortcutDimmed(!screenshotHotkeysEnabled)
        }

        windowTilingSwitch.setOn(windowTilingEnabled, animated: false)
        let needsAX = windowTilingEnabled && !windowTilingActive
        grantAXButton.isHidden = !needsAX
        tilingShortcutLabel.isHidden = needsAX

        if let version = availableUpdateVersion {
            updateBadgeButton.titleText = "Update \(version) ↗"
            updateBadgeButton.isHidden = false
        } else {
            updateBadgeButton.isHidden = true
        }

        notifyDynamicHeightIfNeeded()
    }

    private func buildHardwareHero(contentWidth: CGFloat) -> NSView {
        let colWidth = floor((contentWidth - 25) / 2.0)

        let batTitle = NSTextField(labelWithString: "Battery")
        batTitle.font = LittyTheme.rowSubFont
        batTitle.textColor = .secondaryLabelColor

        batteryLimitSwitch.onToggle = { [weak self] isOn in
            guard let self else { return }
            self.onToggleBatteryLimit(isOn, self.currentBatteryLimitPercent)
        }

        let batSpacer = NSView()
        batSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let batHead = NSStackView(views: [batTitle, batteryInfoBtn, batSpacer, batteryLimitSwitch])
        batHead.orientation = .horizontal
        batHead.alignment = .centerY
        batHead.spacing = 4

        batteryHeroLabel.font = LittyTheme.heroMetricFont
        batteryHeroLabel.textColor = .labelColor

        batterySubLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        batterySubLabel.textColor = .secondaryLabelColor

        let batMetricRow = NSStackView(views: [batteryHeroLabel, batterySubLabel])
        batMetricRow.orientation = .horizontal
        batMetricRow.alignment = .firstBaseline
        batMetricRow.spacing = 5

        batterySlider.onPreviewValue = { [weak self] pct in
            guard let self else { return }
            let rounded = Int(pct.rounded())
            self.currentBatteryLimitPercent = rounded
            self.batteryLimitSwitch.setOn(true, animated: false)
            self.batterySubLabel.stringValue = "≤\(rounded)%"
        }
        batterySlider.onCommitValue = { [weak self] pct in
            guard let self else { return }
            let rounded = Int(pct.rounded())
            self.currentBatteryLimitPercent = rounded
            self.batteryLimitSwitch.setOn(true, animated: false)
            self.onToggleBatteryLimit(true, rounded)
        }

        let leftCol = NSStackView(views: [batHead, batMetricRow, batterySlider])
        leftCol.orientation = .vertical
        leftCol.alignment = .leading
        leftCol.spacing = 7
        leftCol.translatesAutoresizingMaskIntoConstraints = false
        for v in [batHead, batterySlider] {
            v.widthAnchor.constraint(equalTo: leftCol.widthAnchor).isActive = true
        }

        fansTitleLabel.font = LittyTheme.rowSubFont
        fansTitleLabel.textColor = .secondaryLabelColor

        let fanSpacer = NSView()
        fanSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let fanHead = NSStackView(views: [fansTitleLabel, fansInfoBtn, fanSpacer, fanModeControl])
        fanHead.orientation = .horizontal
        fanHead.alignment = .centerY
        fanHead.spacing = 4

        fanHeroLabel.font = LittyTheme.heroMetricFont
        fanHeroLabel.textColor = .labelColor

        fanUnitLabel.font = NSFont.systemFont(ofSize: 10.5, weight: .medium)
        fanUnitLabel.textColor = .tertiaryLabelColor

        fanTempLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        fanTempLabel.textColor = .tertiaryLabelColor
        fanTempLabel.alignment = .right

        let fanTempSpacer = NSView()
        fanTempSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let fanMetricRow = NSStackView(views: [fanHeroLabel, fanUnitLabel, fanTempSpacer, fanTempLabel])
        fanMetricRow.orientation = .horizontal
        fanMetricRow.alignment = .firstBaseline
        fanMetricRow.spacing = 4

        fanSlider.onPreviewValue = { [weak self] pct in
            guard let self else { return }
            let estRPM = self.estimatedRPM(forPercent: pct)
            self.fanHeroLabel.stringValue = "\(estRPM)"
            self.fanModeControl.selection = pct >= 99.0 ? .second : nil
        }
        fanSlider.onCommitValue = { [weak self] pct in
            guard let self else { return }
            self.onSetFansManual(pct, self.latestFans)
        }

        let rightCol = NSStackView(views: [fanHead, fanMetricRow, fanSlider])
        rightCol.orientation = .vertical
        rightCol.alignment = .leading
        rightCol.spacing = 7
        rightCol.translatesAutoresizingMaskIntoConstraints = false
        for v in [fanHead, fanMetricRow, fanSlider] {
            v.widthAnchor.constraint(equalTo: rightCol.widthAnchor).isActive = true
        }

        let vDivider = LittyHairlineDivider(vertical: true)

        let row = NSStackView(views: [leftCol, vDivider, rightCol])
        row.orientation = .horizontal
        row.alignment = .top
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            leftCol.widthAnchor.constraint(equalToConstant: colWidth),
            rightCol.widthAnchor.constraint(equalToConstant: colWidth),
            batHead.heightAnchor.constraint(equalToConstant: 20),
            fanHead.heightAnchor.constraint(equalToConstant: 20),
            vDivider.heightAnchor.constraint(equalTo: leftCol.heightAnchor),
        ])
        return row
    }

    private func buildAwakeAndHelperSection(maxWidth: CGFloat) -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6

        lidTitleLabel.font = LittyTheme.rowTitleMediumFont
        lidTitleLabel.textColor = .labelColor

        lidAwakeSwitch.onToggle = { [weak self] isOn in
            guard let self else { return }
            self.onToggleLidAwake(isOn, self.currentLidDurationSeconds)
        }

        let lidSpacer = NSView()
        lidSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let lidRow = NSStackView(views: [lidTitleLabel, lidInfoBtn, lidSpacer, lidDurationPill, lidAwakeSwitch])
        lidRow.orientation = .horizontal
        lidRow.alignment = .centerY
        lidRow.spacing = 6
        lidRow.translatesAutoresizingMaskIntoConstraints = false
        lidAwakeRowContainer.translatesAutoresizingMaskIntoConstraints = false
        lidAwakeRowContainer.addSubview(lidRow)
        NSLayoutConstraint.activate([
            lidAwakeRowContainer.heightAnchor.constraint(equalToConstant: 24),
            lidRow.leadingAnchor.constraint(equalTo: lidAwakeRowContainer.leadingAnchor),
            lidRow.trailingAnchor.constraint(equalTo: lidAwakeRowContainer.trailingAnchor),
            lidRow.centerYAnchor.constraint(equalTo: lidAwakeRowContainer.centerYAnchor),
        ])

        helperOptInLabel.font = LittyTheme.rowTitleMediumFont
        helperOptInLabel.textColor = .labelColor
        let optSpacer = NSView()
        optSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let optRow = NSStackView(views: [helperOptInLabel, helperOptInInfo, optSpacer, helperEnableBtn])
        optRow.orientation = .horizontal
        optRow.alignment = .centerY
        optRow.spacing = 6
        optRow.translatesAutoresizingMaskIntoConstraints = false
        helperOptInCard.addSubview(optRow)
        NSLayoutConstraint.activate([
            helperOptInCard.heightAnchor.constraint(equalToConstant: 36),
            optRow.leadingAnchor.constraint(equalTo: helperOptInCard.leadingAnchor, constant: 11),
            optRow.trailingAnchor.constraint(equalTo: helperOptInCard.trailingAnchor, constant: -10),
            optRow.centerYAnchor.constraint(equalTo: helperOptInCard.centerYAnchor),
        ])

        helperStatusMessageLabel.font = NSFont.systemFont(ofSize: 10.5)
        helperStatusMessageLabel.textColor = .systemOrange
        helperStatusMessageLabel.maximumNumberOfLines = 2
        helperStatusMessageLabel.preferredMaxLayoutWidth = maxWidth
        helperStatusMessageLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        helperStatusMessageLabel.isHidden = true

        for v in [lidAwakeRowContainer, helperOptInCard, helperStatusMessageLabel] {
            stack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return stack
    }

    private func buildCaptureSection() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8

        let title = NSTextField(labelWithString: "Capture")
        title.font = LittyTheme.rowTitleMediumFont
        title.textColor = .labelColor

        captureHotkeysSwitch.toolTip = "Enable global capture shortcuts"
        captureHotkeysSwitch.onToggle = { [weak self] isOn in
            self?.onToggleScreenshotHotkeys(isOn)
        }

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let head = NSStackView(views: [title, spacer, captureHotkeysSwitch])
        head.orientation = .horizontal
        head.alignment = .centerY
        head.spacing = 7

        let grid = NSStackView(views: [areaTile, screenTile, ocrTile])
        grid.orientation = .horizontal
        grid.distribution = .fillEqually
        grid.spacing = 6

        for v in [head, grid] {
            stack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return stack
    }

    private func buildWindowTilingRow() -> NSView {
        let title = NSTextField(labelWithString: "Window Tiling")
        title.font = LittyTheme.rowTitleMediumFont
        title.textColor = .labelColor

        tilingShortcutLabel.font = LittyTheme.shortcutFont
        tilingShortcutLabel.textColor = .tertiaryLabelColor

        grantAXButton.isHidden = true

        windowTilingSwitch.onToggle = { [weak self] isOn in
            self?.onToggleWindowTiling(isOn)
        }

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [title, tilingShortcutLabel, spacer, grantAXButton, windowTilingSwitch])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 7
        return row
    }

    private func buildBleedWrapper(for child: NSView) -> NSView {
        let wrapper = NSView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        wrapper.clipsToBounds = false
        wrapper.addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: wrapper.topAnchor),
            child.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor),
            child.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: -6),
            child.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: 6),
        ])
        return wrapper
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

        updateBadgeButton.isHidden = true
        updateBadgeButton.toolTip = "Open latest Litty release on GitHub"

        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.clipsToBounds = false
        container.addSubview(settingsBtn)
        container.addSubview(updateBadgeButton)
        container.addSubview(quitBtn)
        NSLayoutConstraint.activate([
            container.heightAnchor.constraint(equalToConstant: 22),
            settingsBtn.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: -6),
            settingsBtn.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            updateBadgeButton.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            updateBadgeButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            quitBtn.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: 6),
            quitBtn.centerYAnchor.constraint(equalTo: container.centerYAnchor),
        ])
        return container
    }

    private func makeHeroPercent(_ percent: Int) -> NSAttributedString {
        let str = NSMutableAttributedString(
            string: "\(percent)",
            attributes: [
                .font: LittyTheme.heroMetricFont,
                .foregroundColor: NSColor.labelColor,
            ]
        )
        str.append(
            NSAttributedString(
                string: "%",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 13.5, weight: .regular),
                    .foregroundColor: NSColor.tertiaryLabelColor,
                ]
            )
        )
        return str
    }

    private func formatBatterySub(battery: BatterySnapshot, limitEnabled: Bool, limitPercent: Int) -> String {
        if limitEnabled {
            return (!battery.isCharging || battery.chargePercent >= limitPercent)
                ? "Cap \(limitPercent)%"
                : "≤\(limitPercent)%"
        }
        let watts = battery.batteryPowerWatts
        if battery.isCharging {
            return String(format: "%+.0fW", watts)
        }
        if battery.isExternalConnected {
            return String(format: "%.0fW AC", max(0, battery.systemLoadWatts))
        }
        return String(format: "%.0fW", abs(watts))
    }

    private func formatAwakeDuration(enabled: Bool, selectedSeconds: Int, remainingSeconds: Int) -> String {
        if !enabled {
            switch selectedSeconds {
            case 3600: return "1h"
            case 7200: return "2h"
            case 14400: return "4h"
            default: return "∞"
            }
        }
        if remainingSeconds < 0 {
            return "∞"
        }
        let totalMins = (remainingSeconds + 59) / 60
        if totalMins <= 1 {
            return "<1m left"
        }
        if totalMins < 60 {
            return "\(totalMins)m left"
        }
        let h = totalMins / 60
        let m = totalMins % 60
        return m == 0 ? "\(h)h left" : "\(h)h \(m)m"
    }

    private func estimatedRPM(forPercent pct: Double) -> Int {
        guard !latestFans.isEmpty else { return 0 }
        let avgMin = latestFans.map(\.minRPM).reduce(0, +) / Double(latestFans.count)
        let avgMax = latestFans.map(\.maxRPM).reduce(0, +) / Double(latestFans.count)
        let est = avgMin + (avgMax - avgMin) * (min(max(pct, 0), 100) / 100.0)
        return est.isFinite ? max(0, Int(est.rounded())) : 0
    }

    private func notifyDynamicHeightIfNeeded() {
        view.layoutSubtreeIfNeeded()
        let contentHeight = mainStack.fittingSize.height + 30
        let clamped = min(max(ceil(contentHeight), 280), 500)
        if abs(clamped - lastReportedHeight) > 1.0 {
            lastReportedHeight = clamped
            onPreferredHeightChanged?(clamped)
        }
    }
}
