import AppKit
import LittyCore
import QuartzCore
import ServiceManagement

final class DashboardViewController: NSViewController {
    private static let safetyTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private let onToggleWindowTiling: (Bool) -> Void
    private let onToggleCapture: (Bool) -> Void
    private let onCaptureScreenshot: (ScreenshotModule.CaptureKind) -> Void
    private let onStartCleanMode: () -> Void
    private let onEnableHelper: () -> Void
    private let onToggleBatteryLimit: (Bool, Int) -> Void
    private let onSetFansAuto: () -> Void
    private let onSetFansManual: (Double, [FanSnapshot]) -> Void
    private let onToggleLidAwake: (Bool, Int) -> Void
    private let onDismissSafetyEvent: () -> Void
    private let onOpenAccessibilitySettings: () -> Void
    private let onOpenSettings: () -> Void
    private let onOpenUpdate: () -> Void
    private let onQuit: () -> Void

    var onPreferredHeightChanged: ((CGFloat) -> Void)?

    private var latestFans: [FanSnapshot] = []
    private var latestHardwareControl: HardwareControlState?
    private var currentBatteryLimitPercent: Int = 80
    private var currentLidDurationSeconds: Int = 3600
    private let mainStack = NSStackView()
    private var lastReportedHeight: CGFloat = 0

    private let safetyBannerCard = LittyCardView(cornerRadius: 10)
    private let safetyBannerTitle = NSTextField(labelWithString: "")
    private let safetyBannerBody = NSTextField(wrappingLabelWithString: "")

    private let hardwareHeroRow = NSStackView()
    private let batteryColumn = NSStackView()
    private let heroVerticalDivider = LittyHairlineDivider(vertical: true)
    private let fansColumn = NSStackView()
    private var batteryColWidthConstraint: NSLayoutConstraint?
    private var fansColWidthConstraint: NSLayoutConstraint?
    private var fansFullWidthConstraint: NSLayoutConstraint?

    private let batteryIconView = NSImageView()
    private var lastBatterySymbolName: String = ""
    private let batteryInfoBtn = LittyInfoButton(tooltip: "Battery telemetry")
    private let batteryLimitSwitch = LittySwitch()
    private let batteryHeroLabel = NSTextField(labelWithString: "—")
    private let batterySubLabel = NSTextField(labelWithString: "")
    private let batterySlider = LittyHairlineSlider(mode: .batteryCap)

    private let fansIconView = NSImageView()
    private var lastFansSymbolName: String = ""
    private let fansTitleLabel = NSTextField(labelWithString: "Fans")
    private let fansInfoBtn = LittyInfoButton(tooltip: "Thermals & fans")
    private let fanlessTagLabel = NSTextField(labelWithString: "Fanless")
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
    private let fanTempPill = NSView()
    private let fanTempLabel = NSTextField(labelWithString: "")
    private let fanSlider = LittyHairlineSlider(mode: .fanSpeed)
    private let fanlessBottomRow = NSStackView()
    private let fanlessCPULabel = NSTextField(labelWithString: "")
    private let fanlessGPULabel = NSTextField(labelWithString: "")

    private let awakeSectionStack = NSStackView()
    private var lidAwakeWrapper = NSView()
    private let lidAwakeRowContainer = NSView()
    private let lidAuraLayer = CAGradientLayer()
    private let lidIconView = NSImageView()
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

    private let helperOptInCard = LittyCardView(cornerRadius: 11)
    private let helperOptInTitle = NSTextField(labelWithString: "Unlock Hardware Controls")
    private let helperOptInSub = NSTextField(wrappingLabelWithString: "Battery Cap, Manual Fans, Lid-Closed Awake")
    private lazy var helperEnableBtn = LittyTactileButton(style: .primaryPill(title: "Set Up")) { [weak self] in
        self?.onEnableHelper()
    }
    private let helperStatusMessageLabel = NSTextField(wrappingLabelWithString: "")

    private let captureSwitch = LittySwitch()
    private lazy var areaTile = LittyCaptureTileButton(title: "Area", shortcut: "⌘⇧2", symbolName: "viewfinder") { [weak self] in
        self?.onCaptureScreenshot(.area)
    }
    private lazy var screenTile = LittyCaptureTileButton(title: "Screen", shortcut: "⌘⇧1", symbolName: "macwindow") { [weak self] in
        self?.onCaptureScreenshot(.fullscreen)
    }
    private lazy var ocrTile = LittyCaptureTileButton(title: "Text", shortcut: "⌃⌥⌘O", symbolName: "text.viewfinder") { [weak self] in
        self?.onCaptureScreenshot(.ocr)
    }

    private let tilingShortcutLabel = NSTextField(labelWithString: "⌃⌥ Arrows")
    private lazy var grantAXButton = LittyTactileButton(style: .compactPill(title: "Grant AX")) { [weak self] in
        self?.onOpenAccessibilitySettings()
    }
    private let windowTilingSwitch = LittySwitch()

    private lazy var cleanRow = LittyGhostActionRow(title: "Clean Mode", trailing: "Start →", symbolName: "sparkles") { [weak self] in
        self?.onStartCleanMode()
    }
    private let footerVersionLabel = NSTextField(labelWithString: "")
    private lazy var updateBadgeButton = LittyTactileButton(style: .plainText(title: "", accent: .caution, pillBackground: true)) { [weak self] in
        self?.onOpenUpdate()
    }

    init(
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
        onQuit: @escaping () -> Void
    ) {
        self.onToggleWindowTiling = onToggleWindowTiling
        self.onToggleCapture = onToggleCapture
        self.onCaptureScreenshot = onCaptureScreenshot
        self.onStartCleanMode = onStartCleanMode
        self.onEnableHelper = onEnableHelper
        self.onToggleBatteryLimit = onToggleBatteryLimit
        self.onSetFansAuto = onSetFansAuto
        self.onSetFansManual = onSetFansManual
        self.onToggleLidAwake = onToggleLidAwake
        self.onDismissSafetyEvent = onDismissSafetyEvent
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
        let root = PopoverRootView(frame: NSRect(x: 0, y: 0, width: LittyTheme.popoverWidth, height: 368))
        root.material = .popover
        root.blendingMode = .behindWindow
        root.state = .active
        root.onOpenSettingsShortcut = { [weak self] in
            self?.onOpenSettings()
        }

        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 10
        mainStack.clipsToBounds = false
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(mainStack)

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            mainStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: LittyTheme.outerPadding),
            mainStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -LittyTheme.outerPadding),
            mainStack.widthAnchor.constraint(equalToConstant: contentWidth),
            mainStack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -13),
        ])

        let safetyBanner = buildSafetyBanner(maxWidth: contentWidth)
        let hardwareHero = buildHardwareHero(contentWidth: contentWidth)
        let awakeSection = buildAwakeAndHelperSection(maxWidth: contentWidth)
        let sepHardwareActions = LittyHairlineDivider()
        let actionsSection = buildActionsSection()
        let sepFooter = LittyHairlineDivider()
        let footerRow = buildFooterRow()

        let ordered: [NSView] = [
            safetyBanner,
            hardwareHero,
            awakeSection,
            sepHardwareActions,
            actionsSection,
            sepFooter,
            footerRow,
        ]

        for v in ordered {
            mainStack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true
        }

        mainStack.setCustomSpacing(10, after: safetyBanner)
        mainStack.setCustomSpacing(9, after: hardwareHero)
        mainStack.setCustomSpacing(10, after: awakeSection)
        mainStack.setCustomSpacing(11, after: sepHardwareActions)
        mainStack.setCustomSpacing(10, after: actionsSection)
        mainStack.setCustomSpacing(8, after: sepFooter)

        self.view = root
    }

    func update(
        telemetry: HardwareTelemetry,
        windowTilingEnabled: Bool,
        windowTilingActive: Bool,
        screenshotHotkeysEnabled: Bool,
        hardwareControl: HardwareControlState?,
        availableUpdateVersion: String? = nil
    ) {
        latestFans = telemetry.fans
        latestHardwareControl = hardwareControl

        let dark = LittyTheme.isDark(view.effectiveAppearance)
        let helperReady = (hardwareControl?.isHelperInteractive == true)
        let hasBattery = (telemetry.battery != nil)
        let canLimitBattery = helperReady && hasBattery && telemetry.batteryBackend != .readOnlyNativeFallback

        if let safetyMsg = hardwareControl?.lastSafetyEventMessage, !safetyMsg.isEmpty {
            if let ts = hardwareControl?.lastSafetyEventTimestamp {
                safetyBannerTitle.stringValue = "Safety cutoff at \(Self.safetyTimeFormatter.string(from: ts))"
            } else {
                safetyBannerTitle.stringValue = "Safety cutoff"
            }
            safetyBannerBody.stringValue = safetyMsg
            safetyBannerCard.isHidden = false
        } else {
            safetyBannerCard.isHidden = true
        }

        batteryColumn.isHidden = !hasBattery
        heroVerticalDivider.isHidden = !hasBattery
        if hasBattery {
            fansFullWidthConstraint?.isActive = false
            batteryColWidthConstraint?.isActive = true
            fansColWidthConstraint?.isActive = true
        } else {
            batteryColWidthConstraint?.isActive = false
            fansColWidthConstraint?.isActive = false
            fansFullWidthConstraint?.isActive = true
        }

        let limitEnabled = (hardwareControl?.batteryLimitEnabled == true)
        if let hwLimit = hardwareControl?.batteryLimitPercent, !batterySlider.isDragging {
            currentBatteryLimitPercent = hwLimit
        }

        if let b = telemetry.battery {
            let batSymbol: String
            if b.isCharging {
                batSymbol = "battery.100.bolt"
            } else if b.chargePercent >= 88 {
                batSymbol = "battery.100"
            } else if b.chargePercent >= 63 {
                batSymbol = "battery.75"
            } else if b.chargePercent >= 38 {
                batSymbol = "battery.50"
            } else if b.chargePercent >= 13 {
                batSymbol = "battery.25"
            } else {
                batSymbol = "battery.0"
            }
            if batSymbol != lastBatterySymbolName {
                lastBatterySymbolName = batSymbol
                let cfg = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .regular)
                batteryIconView.image = NSImage(systemSymbolName: batSymbol, accessibilityDescription: nil)?
                    .withSymbolConfiguration(cfg)
            }
            batteryHeroLabel.attributedStringValue = LittyTheme.makeHeroNumber("\(b.chargePercent)", suffix: "%")
            if !batterySlider.isDragging {
                batterySubLabel.stringValue = formatBatterySub(
                    battery: b,
                    limitEnabled: limitEnabled,
                    limitPercent: currentBatteryLimitPercent
                )
            }
            let healthStr = b.healthPercent.map { String(format: "%.1f%% health", $0) } ?? "Health unknown"
            let dragHint = canLimitBattery
                ? "\nDrag slider to set Charge Limit (60-90%)."
                : (telemetry.batteryBackend == .readOnlyNativeFallback
                    ? "\nDirect SMC cap unavailable on this Mac; use macOS Battery settings."
                    : "")
            batteryInfoBtn.update(
                tooltip: "\(b.statusText), \(healthStr), \(b.cycleCount) cycles\nBattery temp: \(String(format: "%.1f °C", b.temperatureC)), Load: \(String(format: "%.1f W", max(0, b.systemLoadWatts)))\nSMC Backend: \(telemetry.batteryBackend.displayName)\(dragHint)"
            )
            batterySlider.isHidden = !helperReady
            batterySlider.update(
                fillFraction: CGFloat(b.chargePercent) / 100.0,
                thumbFraction: CGFloat(currentBatteryLimitPercent) / 100.0,
                isActive: limitEnabled,
                interactive: canLimitBattery
            )
        } else {
            batteryHeroLabel.stringValue = "—"
            batterySubLabel.stringValue = ""
            batterySlider.isHidden = true
        }

        batteryLimitSwitch.isHidden = !helperReady
        batteryLimitSwitch.isEnabled = canLimitBattery
        batteryLimitSwitch.setAccessibilityLabel("Battery Charge Limit")
        if !batterySlider.isDragging {
            batteryLimitSwitch.setOn(limitEnabled, animated: false)
        }

        let cpu = telemetry.thermals.cpuMaxC
        let gpu = telemetry.thermals.gpuMaxC
        let peak = telemetry.thermals.socPeakC ?? cpu ?? gpu
        let tempStr = peak.map { String(format: "%.0f°", $0) } ?? "—"
        let hasFans = !telemetry.isFanless && !telemetry.fans.isEmpty
        let fansSymbol = hasFans ? "fan" : "thermometer.medium"
        if fansSymbol != lastFansSymbolName {
            lastFansSymbolName = fansSymbol
            let cfg = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .regular)
            fansIconView.image = NSImage(systemSymbolName: fansSymbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(cfg)
        }

        fansTitleLabel.stringValue = hasFans ? (hasBattery ? "Fans" : "Fans & Thermals") : "Thermals"
        fanlessTagLabel.isHidden = hasFans
        fanModeControl.isHidden = !(helperReady && hasFans)
        fanSlider.isHidden = !(helperReady && hasFans)
        fanlessBottomRow.isHidden = hasFans || !helperReady
        fanTempPill.isHidden = !hasFans || peak == nil

        let fanLines = telemetry.fans.map {
            String(format: "Fan %d: %.0f RPM (%.0f-%.0f), %@", $0.index + 1, $0.actualRPM, $0.minRPM, $0.maxRPM, $0.isManualMode ? "Manual" : "Auto")
        }.joined(separator: "\n")
        let thermLine = "CPU Peak: \(cpu.map { String(format: "%.1f °C", $0) } ?? "-"), GPU Peak: \(gpu.map { String(format: "%.1f °C", $0) } ?? "-")"
        fansInfoBtn.update(
            tooltip: fanLines.isEmpty
                ? thermLine
                : "\(thermLine)\n\(fanLines)\nDrag slider to 0% for Auto. Auto-reverts at ≥95°C or 10s crash."
        )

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
                fanHeroLabel.attributedStringValue = LittyTheme.makeHeroNumber("\(safeRPM)")
                fanUnitLabel.stringValue = "RPM"
            }

            updateThermalPill(peak: peak, text: tempStr, dark: dark)

            let sliderFrac: CGFloat
            if isManual {
                sliderFrac = CGFloat(min(max(manualPct / 100.0, 0.04), 1.0))
            } else {
                let avgMax = telemetry.fans.map(\.maxRPM).reduce(0, +) / Double(telemetry.fans.count)
                sliderFrac = (safeRPM <= 10 || avgMax <= 0) ? 0 : CGFloat(min(max(avgRPM / avgMax, 0), 1))
            }
            fanSlider.update(
                fillFraction: sliderFrac,
                thumbFraction: sliderFrac,
                isActive: isManual,
                interactive: helperReady
            )
        } else {
            fanHeroLabel.attributedStringValue = LittyTheme.makeHeroNumber(tempStr)
            fanUnitLabel.stringValue = "SoC"
            fanlessCPULabel.stringValue = "CPU \(cpu.map { String(format: "%.0f°", $0) } ?? "—")"
            fanlessGPULabel.stringValue = "GPU \(gpu.map { String(format: "%.0f°", $0) } ?? "—")"
        }

        let showLidAwake = helperReady && hasBattery
        lidAwakeWrapper.isHidden = !showLidAwake
        helperOptInCard.isHidden = helperReady

        if showLidAwake, let hw = hardwareControl {
            lidAwakeSwitch.setOn(hw.lidAwakeEnabled, animated: false)
            lidAwakeSwitch.setAccessibilityLabel("Lid-Closed Awake")
            currentLidDurationSeconds = hw.lidAwakeDurationSeconds
            let activeAccent = LittyAccent.caution.color(dark: dark)
            lidTitleLabel.textColor = hw.lidAwakeEnabled ? activeAccent : .labelColor
            lidIconView.contentTintColor = hw.lidAwakeEnabled ? activeAccent : .secondaryLabelColor
            updateLidAwakeAura(active: hw.lidAwakeEnabled, dark: dark)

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
        } else if !helperReady {
            let availability = hardwareControl?.helperAvailability ?? .notInstalled
            switch availability {
            case .requiresApproval:
                helperOptInTitle.stringValue = "Approve in Login Items"
                helperOptInSub.stringValue = "Allow Litty in System Settings → Login Items to activate hardware controls."
                helperEnableBtn.titleText = "Open"
                helperEnableBtn.isEnabled = true
                helperOptInCard.statusAccent = .caution
            case .verifying:
                helperOptInTitle.stringValue = "Connecting to Helper"
                helperOptInSub.stringValue = "Verifying background hardware daemon…"
                helperEnableBtn.titleText = "Checking…"
                helperEnableBtn.isEnabled = false
                helperOptInCard.statusAccent = nil
            case .signingRequired(isRegisteredInLoginItems: true):
                helperOptInTitle.stringValue = "Helper Blocked by macOS"
                helperOptInSub.stringValue = "Ad-hoc builds can't run root daemons. Remove it or build with a Keychain cert."
                helperEnableBtn.titleText = "Remove"
                helperEnableBtn.isEnabled = true
                helperOptInCard.statusAccent = .caution
            case .signingRequired(isRegisteredInLoginItems: false):
                helperOptInTitle.stringValue = "Hardware Controls Need Signing"
                helperOptInSub.stringValue = "Ad-hoc releases run Workspace tools only. Build with a Keychain cert to unlock."
                helperEnableBtn.titleText = "Guide ↗"
                helperEnableBtn.isEnabled = true
                helperOptInCard.statusAccent = nil
            case let .unreachable(reason):
                helperOptInTitle.stringValue = "Hardware Helper Unreachable"
                helperOptInSub.stringValue = reason.isEmpty
                    ? "Daemon didn't respond. Retry or check Login Items."
                    : "\(reason). Retry or check Login Items."
                helperEnableBtn.titleText = "Retry"
                helperEnableBtn.isEnabled = true
                helperOptInCard.statusAccent = .caution
            case .notInstalled, .ready:
                if let persistent = hardwareControl?.persistentHelperMessage, !persistent.isEmpty {
                    helperOptInTitle.stringValue = "Hardware Helper Setup"
                    helperOptInSub.stringValue = persistent
                    helperEnableBtn.titleText = "Retry"
                    helperEnableBtn.isEnabled = true
                    helperOptInCard.statusAccent = .caution
                } else {
                    helperOptInTitle.stringValue = "Unlock Hardware Controls"
                    helperOptInSub.stringValue = hasBattery
                        ? "Battery Cap, Manual Fans, Lid-Closed Awake"
                        : "Manual Fan Control, Thermal Safeguards"
                    helperEnableBtn.titleText = "Set Up"
                    helperEnableBtn.isEnabled = true
                    helperOptInCard.statusAccent = nil
                }
            }
        }

        if let msg = hardwareControl?.statusMessage, !msg.isEmpty {
            helperStatusMessageLabel.stringValue = msg
            helperStatusMessageLabel.isHidden = false
        } else {
            helperStatusMessageLabel.isHidden = true
        }
        awakeSectionStack.isHidden = lidAwakeWrapper.isHidden && helperOptInCard.isHidden && helperStatusMessageLabel.isHidden

        captureSwitch.setOn(screenshotHotkeysEnabled, animated: false)
        captureSwitch.setAccessibilityLabel("Capture")
        for tile in [areaTile, screenTile, ocrTile] {
            tile.isEnabled = screenshotHotkeysEnabled
        }

        windowTilingSwitch.setOn(windowTilingEnabled, animated: false)
        windowTilingSwitch.setAccessibilityLabel("Window Tiling")
        let needsAX = windowTilingEnabled && !windowTilingActive
        grantAXButton.isHidden = !needsAX
        tilingShortcutLabel.isHidden = needsAX

        if let version = availableUpdateVersion {
            updateBadgeButton.titleText = "Update \(version) ↗"
            updateBadgeButton.isHidden = false
            footerVersionLabel.isHidden = true
        } else {
            updateBadgeButton.isHidden = true
            footerVersionLabel.isHidden = false
        }

        notifyDynamicHeightIfNeeded()
    }

    private func buildSafetyBanner(maxWidth: CGFloat) -> NSView {
        safetyBannerCard.statusAccent = .caution
        safetyBannerCard.isHidden = true

        safetyBannerTitle.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        safetyBannerTitle.textColor = .labelColor

        let dismissBtn = LittyTactileButton(style: .plainText(title: "✕")) { [weak self] in
            self?.onDismissSafetyEvent()
        }
        dismissBtn.setAccessibilityLabel("Dismiss safety notice")

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let head = NSStackView(views: [safetyBannerTitle, spacer, dismissBtn])
        head.orientation = .horizontal
        head.alignment = .centerY

        safetyBannerBody.font = NSFont.systemFont(ofSize: 11)
        safetyBannerBody.textColor = .secondaryLabelColor
        safetyBannerBody.preferredMaxLayoutWidth = maxWidth - 22
        safetyBannerBody.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let stack = NSStackView(views: [head, safetyBannerBody])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        safetyBannerCard.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: safetyBannerCard.topAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: safetyBannerCard.leadingAnchor, constant: 11),
            stack.trailingAnchor.constraint(equalTo: safetyBannerCard.trailingAnchor, constant: -8),
            stack.bottomAnchor.constraint(equalTo: safetyBannerCard.bottomAnchor, constant: -9),
            head.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
        return safetyBannerCard
    }

    private func buildHardwareHero(contentWidth: CGFloat) -> NSView {
        let colWidth = floor((contentWidth - 25) / 2.0)

        batteryIconView.contentTintColor = .secondaryLabelColor
        batteryIconView.imageAlignment = .alignCenter
        batteryIconView.imageScaling = .scaleProportionallyDown
        batteryIconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            batteryIconView.widthAnchor.constraint(equalToConstant: 14),
            batteryIconView.heightAnchor.constraint(equalToConstant: 11),
        ])

        let batTitle = NSTextField(labelWithString: "Battery")
        batTitle.font = LittyTheme.rowSubFont
        batTitle.textColor = .secondaryLabelColor
        batTitle.setContentCompressionResistancePriority(.required, for: .horizontal)

        batteryLimitSwitch.onToggle = { [weak self] isOn in
            guard let self else { return }
            self.onToggleBatteryLimit(isOn, self.currentBatteryLimitPercent)
        }

        let batSpacer = NSView()
        batSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let batHead = NSStackView(views: [batteryIconView, batTitle, batteryInfoBtn, batSpacer, batteryLimitSwitch])
        batHead.orientation = .horizontal
        batHead.alignment = .centerY
        batHead.spacing = 4

        batteryHeroLabel.font = LittyTheme.heroMetricFont
        batteryHeroLabel.textColor = .labelColor
        batteryHeroLabel.translatesAutoresizingMaskIntoConstraints = false
        batteryHeroLabel.setContentHuggingPriority(.required, for: .horizontal)

        batterySubLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        batterySubLabel.textColor = .secondaryLabelColor
        batterySubLabel.lineBreakMode = .byTruncatingTail
        batterySubLabel.translatesAutoresizingMaskIntoConstraints = false
        batterySubLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let batMetricRow = NSView()
        batMetricRow.translatesAutoresizingMaskIntoConstraints = false
        batMetricRow.addSubview(batteryHeroLabel)
        batMetricRow.addSubview(batterySubLabel)
        NSLayoutConstraint.activate([
            batMetricRow.heightAnchor.constraint(equalToConstant: 31),
            batteryHeroLabel.leadingAnchor.constraint(equalTo: batMetricRow.leadingAnchor),
            batteryHeroLabel.centerYAnchor.constraint(equalTo: batMetricRow.centerYAnchor),
            batterySubLabel.leadingAnchor.constraint(equalTo: batteryHeroLabel.trailingAnchor, constant: 5),
            batterySubLabel.trailingAnchor.constraint(lessThanOrEqualTo: batMetricRow.trailingAnchor),
            batterySubLabel.firstBaselineAnchor.constraint(equalTo: batteryHeroLabel.firstBaselineAnchor),
        ])

        batterySlider.onPreviewValue = { [weak self] pct in
            guard let self else { return }
            let rounded = Int(pct.rounded())
            self.currentBatteryLimitPercent = rounded
            self.batteryLimitSwitch.setOn(true, animated: false)
            self.batterySubLabel.stringValue = "Cap \(rounded)%"
        }
        batterySlider.onCommitValue = { [weak self] pct in
            guard let self else { return }
            let rounded = Int(pct.rounded())
            self.currentBatteryLimitPercent = rounded
            self.batteryLimitSwitch.setOn(true, animated: false)
            self.onToggleBatteryLimit(true, rounded)
        }

        batteryColumn.orientation = .vertical
        batteryColumn.alignment = .leading
        batteryColumn.spacing = 6
        batteryColumn.translatesAutoresizingMaskIntoConstraints = false
        for v in [batHead, batMetricRow, batterySlider] {
            batteryColumn.addArrangedSubview(v)
        }
        for v in [batHead, batMetricRow, batterySlider] {
            v.widthAnchor.constraint(equalTo: batteryColumn.widthAnchor).isActive = true
        }

        fansIconView.contentTintColor = .secondaryLabelColor
        fansIconView.imageAlignment = .alignCenter
        fansIconView.imageScaling = .scaleProportionallyDown
        fansIconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            fansIconView.widthAnchor.constraint(equalToConstant: 12),
            fansIconView.heightAnchor.constraint(equalToConstant: 12),
        ])

        fansTitleLabel.font = LittyTheme.rowSubFont
        fansTitleLabel.textColor = .secondaryLabelColor
        fansTitleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        fanlessTagLabel.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        fanlessTagLabel.textColor = .tertiaryLabelColor
        fanlessTagLabel.isHidden = true

        let fanSpacer = NSView()
        fanSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let fanHead = NSStackView(views: [fansIconView, fansTitleLabel, fansInfoBtn, fanSpacer, fanlessTagLabel, fanModeControl])
        fanHead.orientation = .horizontal
        fanHead.alignment = .centerY
        fanHead.spacing = 3

        fanHeroLabel.font = LittyTheme.heroMetricFont
        fanHeroLabel.textColor = .labelColor
        fanHeroLabel.translatesAutoresizingMaskIntoConstraints = false
        fanHeroLabel.setContentHuggingPriority(.required, for: .horizontal)

        fanUnitLabel.font = NSFont.systemFont(ofSize: 10.5, weight: .medium)
        fanUnitLabel.textColor = .tertiaryLabelColor
        fanUnitLabel.translatesAutoresizingMaskIntoConstraints = false
        fanUnitLabel.setContentHuggingPriority(.required, for: .horizontal)

        fanTempPill.wantsLayer = true
        fanTempPill.layer?.cornerRadius = 5
        fanTempPill.layer?.cornerCurve = .continuous
        fanTempPill.translatesAutoresizingMaskIntoConstraints = false

        fanTempLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        fanTempLabel.textColor = .tertiaryLabelColor
        fanTempLabel.alignment = .right
        fanTempLabel.translatesAutoresizingMaskIntoConstraints = false
        fanTempLabel.setContentHuggingPriority(.required, for: .horizontal)
        fanTempPill.addSubview(fanTempLabel)
        NSLayoutConstraint.activate([
            fanTempLabel.topAnchor.constraint(equalTo: fanTempPill.topAnchor, constant: 1),
            fanTempLabel.bottomAnchor.constraint(equalTo: fanTempPill.bottomAnchor, constant: -1),
            fanTempLabel.leadingAnchor.constraint(equalTo: fanTempPill.leadingAnchor, constant: 4),
            fanTempLabel.trailingAnchor.constraint(equalTo: fanTempPill.trailingAnchor, constant: -4),
        ])

        let fanMetricRow = NSView()
        fanMetricRow.translatesAutoresizingMaskIntoConstraints = false
        fanMetricRow.addSubview(fanHeroLabel)
        fanMetricRow.addSubview(fanUnitLabel)
        fanMetricRow.addSubview(fanTempPill)
        NSLayoutConstraint.activate([
            fanMetricRow.heightAnchor.constraint(equalToConstant: 31),
            fanHeroLabel.leadingAnchor.constraint(equalTo: fanMetricRow.leadingAnchor),
            fanHeroLabel.centerYAnchor.constraint(equalTo: fanMetricRow.centerYAnchor),
            fanUnitLabel.leadingAnchor.constraint(equalTo: fanHeroLabel.trailingAnchor, constant: 4),
            fanUnitLabel.firstBaselineAnchor.constraint(equalTo: fanHeroLabel.firstBaselineAnchor),
            fanTempLabel.firstBaselineAnchor.constraint(equalTo: fanHeroLabel.firstBaselineAnchor),
            fanTempPill.trailingAnchor.constraint(equalTo: fanMetricRow.trailingAnchor),
            fanTempPill.leadingAnchor.constraint(greaterThanOrEqualTo: fanUnitLabel.trailingAnchor, constant: 4),
        ])

        fanSlider.onPreviewValue = { [weak self] pct in
            guard let self else { return }
            if pct <= 0.5 {
                self.fanHeroLabel.attributedStringValue = LittyTheme.makeHeroNumber("Auto")
                self.fanUnitLabel.stringValue = ""
                self.fanModeControl.selection = .first
            } else {
                let estRPM = self.estimatedRPM(forPercent: pct)
                self.fanHeroLabel.attributedStringValue = LittyTheme.makeHeroNumber("\(estRPM)")
                self.fanUnitLabel.stringValue = "RPM"
                self.fanModeControl.selection = pct >= 99.0 ? .second : nil
            }
        }
        fanSlider.onCommitValue = { [weak self] pct in
            guard let self else { return }
            if pct <= 0.5 {
                self.onSetFansAuto()
            } else {
                self.onSetFansManual(pct, self.latestFans)
            }
        }

        fanlessCPULabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        fanlessCPULabel.textColor = .secondaryLabelColor
        fanlessGPULabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        fanlessGPULabel.textColor = .secondaryLabelColor
        let fanlessSpacer = NSView()
        fanlessSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        fanlessBottomRow.orientation = .horizontal
        fanlessBottomRow.alignment = .centerY
        fanlessBottomRow.addArrangedSubview(fanlessCPULabel)
        fanlessBottomRow.addArrangedSubview(fanlessSpacer)
        fanlessBottomRow.addArrangedSubview(fanlessGPULabel)
        fanlessBottomRow.heightAnchor.constraint(equalToConstant: 18).isActive = true
        fanlessBottomRow.isHidden = true

        fansColumn.orientation = .vertical
        fansColumn.alignment = .leading
        fansColumn.spacing = 6
        fansColumn.translatesAutoresizingMaskIntoConstraints = false
        for v in [fanHead, fanMetricRow, fanSlider, fanlessBottomRow] {
            fansColumn.addArrangedSubview(v)
        }
        for v in [fanHead, fanMetricRow, fanSlider, fanlessBottomRow] {
            v.widthAnchor.constraint(equalTo: fansColumn.widthAnchor).isActive = true
        }

        hardwareHeroRow.orientation = .horizontal
        hardwareHeroRow.alignment = .top
        hardwareHeroRow.spacing = 12
        hardwareHeroRow.translatesAutoresizingMaskIntoConstraints = false
        for v in [batteryColumn, heroVerticalDivider, fansColumn] {
            hardwareHeroRow.addArrangedSubview(v)
        }

        let batW = batteryColumn.widthAnchor.constraint(equalToConstant: colWidth)
        let fanW = fansColumn.widthAnchor.constraint(equalToConstant: colWidth)
        let fanFullW = fansColumn.widthAnchor.constraint(equalToConstant: contentWidth)
        batteryColWidthConstraint = batW
        fansColWidthConstraint = fanW
        fansFullWidthConstraint = fanFullW

        NSLayoutConstraint.activate([
            batW,
            fanW,
            batHead.heightAnchor.constraint(equalToConstant: 21),
            fanHead.heightAnchor.constraint(equalToConstant: 21),
            heroVerticalDivider.heightAnchor.constraint(equalTo: batteryColumn.heightAnchor),
        ])
        return hardwareHeroRow
    }

    private func buildAwakeAndHelperSection(maxWidth: CGFloat) -> NSView {
        let stack = awakeSectionStack
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.clipsToBounds = false

        lidAwakeRowContainer.wantsLayer = true
        lidAwakeRowContainer.layer?.cornerRadius = 9
        lidAwakeRowContainer.layer?.cornerCurve = .continuous
        lidAwakeRowContainer.layer?.borderWidth = 0.75
        lidAwakeRowContainer.layer?.masksToBounds = true
        lidAuraLayer.startPoint = CGPoint(x: 0.0, y: 0.5)
        lidAuraLayer.endPoint = CGPoint(x: 1.0, y: 0.5)
        lidAwakeRowContainer.layer?.addSublayer(lidAuraLayer)

        let iconCfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .medium)
        lidIconView.image = NSImage(systemSymbolName: "sun.max", accessibilityDescription: nil)?
            .withSymbolConfiguration(iconCfg)
        lidIconView.contentTintColor = .secondaryLabelColor

        lidTitleLabel.font = LittyTheme.rowTitleMediumFont
        lidTitleLabel.textColor = .labelColor

        lidAwakeSwitch.onToggle = { [weak self] isOn in
            guard let self else { return }
            self.onToggleLidAwake(isOn, self.currentLidDurationSeconds)
        }

        let lidSpacer = NSView()
        lidSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let lidRow = NSStackView(views: [lidIconView, lidTitleLabel, lidInfoBtn, lidSpacer, lidDurationPill, lidAwakeSwitch])
        lidRow.orientation = .horizontal
        lidRow.alignment = .centerY
        lidRow.spacing = 5
        lidRow.translatesAutoresizingMaskIntoConstraints = false
        lidAwakeRowContainer.translatesAutoresizingMaskIntoConstraints = false
        lidAwakeRowContainer.addSubview(lidRow)
        NSLayoutConstraint.activate([
            lidAwakeRowContainer.heightAnchor.constraint(equalToConstant: 32),
            lidRow.leadingAnchor.constraint(equalTo: lidAwakeRowContainer.leadingAnchor, constant: 8),
            lidRow.trailingAnchor.constraint(equalTo: lidAwakeRowContainer.trailingAnchor, constant: -8),
            lidRow.centerYAnchor.constraint(equalTo: lidAwakeRowContainer.centerYAnchor),
        ])

        lidAwakeWrapper = buildBleedWrapper(for: lidAwakeRowContainer, bleed: 8)

        helperOptInTitle.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        helperOptInTitle.textColor = .labelColor
        helperOptInSub.font = NSFont.systemFont(ofSize: 10.5, weight: .regular)
        helperOptInSub.textColor = .secondaryLabelColor
        helperOptInSub.preferredMaxLayoutWidth = maxWidth - 94
        helperOptInSub.maximumNumberOfLines = 3
        helperOptInSub.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let optText = NSStackView(views: [helperOptInTitle, helperOptInSub])
        optText.orientation = .vertical
        optText.alignment = .leading
        optText.spacing = 2

        let optSpacer = NSView()
        optSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let optRow = NSStackView(views: [optText, optSpacer, helperEnableBtn])
        optRow.orientation = .horizontal
        optRow.alignment = .centerY
        optRow.spacing = 8
        optRow.translatesAutoresizingMaskIntoConstraints = false
        helperOptInCard.addSubview(optRow)
        NSLayoutConstraint.activate([
            optRow.topAnchor.constraint(equalTo: helperOptInCard.topAnchor, constant: 10),
            optRow.bottomAnchor.constraint(equalTo: helperOptInCard.bottomAnchor, constant: -10),
            optRow.leadingAnchor.constraint(equalTo: helperOptInCard.leadingAnchor, constant: 12),
            optRow.trailingAnchor.constraint(equalTo: helperOptInCard.trailingAnchor, constant: -11),
        ])

        helperStatusMessageLabel.font = NSFont.systemFont(ofSize: 10.5)
        helperStatusMessageLabel.textColor = .systemOrange
        helperStatusMessageLabel.maximumNumberOfLines = 2
        helperStatusMessageLabel.preferredMaxLayoutWidth = maxWidth
        helperStatusMessageLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        helperStatusMessageLabel.isHidden = true

        for v in [lidAwakeWrapper, helperOptInCard, helperStatusMessageLabel] {
            stack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return stack
    }

    private func buildActionsSection() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 9
        stack.clipsToBounds = false

        let captureTitle = NSTextField(labelWithString: "Capture")
        captureTitle.font = LittyTheme.rowSubFont
        captureTitle.textColor = .secondaryLabelColor
        captureSwitch.onToggle = { [weak self] isOn in
            self?.onToggleCapture(isOn)
        }
        let captureSpacer = NSView()
        captureSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let captureHeader = NSStackView(views: [captureTitle, captureSpacer, captureSwitch])
        captureHeader.orientation = .horizontal
        captureHeader.alignment = .centerY

        let grid = NSStackView(views: [areaTile, screenTile, ocrTile])
        grid.orientation = .horizontal
        grid.distribution = .fillEqually
        grid.spacing = 8

        let tilingRow = buildWindowTilingRow()
        let cleanWrapper = buildBleedWrapper(for: cleanRow, bleed: 6)

        for v in [captureHeader, grid, tilingRow, cleanWrapper] {
            stack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        stack.setCustomSpacing(7, after: captureHeader)
        stack.setCustomSpacing(12, after: grid)
        stack.setCustomSpacing(6, after: tilingRow)
        return stack
    }

    private func buildWindowTilingRow() -> NSView {
        let iconView = NSImageView()
        let cfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .regular)
        iconView.image = NSImage(systemSymbolName: "rectangle.split.2x1", accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg)
        iconView.contentTintColor = .secondaryLabelColor

        let title = NSTextField(labelWithString: "Window Tiling")
        title.font = LittyTheme.rowTitleMediumFont
        title.textColor = .labelColor

        tilingShortcutLabel.font = LittyTheme.shortcutFont
        tilingShortcutLabel.textColor = .tertiaryLabelColor
        tilingShortcutLabel.toolTip = "⌃⌥ Arrows (halves & repeat thirds), ⌃⌥ ↑← quarters, ⌃⌥ ↵ fill, ⌃⌥ C center, ⌃⌥⌘ ←/→ display"

        grantAXButton.isHidden = true

        windowTilingSwitch.onToggle = { [weak self] isOn in
            self?.onToggleWindowTiling(isOn)
        }

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [iconView, title, tilingShortcutLabel, spacer, grantAXButton, windowTilingSwitch])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        return row
    }

    private func buildBleedWrapper(for child: NSView, bleed: CGFloat = 6) -> NSView {
        let wrapper = NSView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        wrapper.clipsToBounds = false
        wrapper.addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: wrapper.topAnchor),
            child.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor),
            child.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: -bleed),
            child.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: bleed),
        ])
        return wrapper
    }

    private func buildFooterRow() -> NSView {
        let settingsBtn = LittyTactileButton(style: .plainText(title: "Settings…", symbolName: "gearshape")) { [weak self] in
            self?.onOpenSettings()
        }
        settingsBtn.toolTip = "Open Settings (⌘,)"

        let quitBtn = LittyTactileButton(style: .plainText(title: "Quit", symbolName: "power", hoverAccent: .danger)) { [weak self] in
            self?.onQuit()
        }
        let appName = LittyChannel.currentMainBundle.displayName
        quitBtn.toolTip = "Quit \(appName) and revert all hardware overrides"

        let shortVer = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.1.1"
        footerVersionLabel.stringValue = shortVer.hasPrefix("v") ? shortVer : "v\(shortVer)"
        footerVersionLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)
        footerVersionLabel.textColor = .tertiaryLabelColor
        footerVersionLabel.alignment = .center
        footerVersionLabel.toolTip = "\(appName) v\(shortVer) (Up to date)"
        footerVersionLabel.translatesAutoresizingMaskIntoConstraints = false

        updateBadgeButton.isHidden = true
        updateBadgeButton.toolTip = "Open latest Litty release on GitHub"

        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.clipsToBounds = false
        container.addSubview(settingsBtn)
        container.addSubview(footerVersionLabel)
        container.addSubview(updateBadgeButton)
        container.addSubview(quitBtn)
        NSLayoutConstraint.activate([
            container.heightAnchor.constraint(equalToConstant: 22),
            settingsBtn.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: -6),
            settingsBtn.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            footerVersionLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            footerVersionLabel.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            updateBadgeButton.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            updateBadgeButton.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            quitBtn.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: 6),
            quitBtn.centerYAnchor.constraint(equalTo: container.centerYAnchor),
        ])
        return container
    }

    private func updateThermalPill(peak: Double?, text: String, dark: Bool) {
        fanTempLabel.stringValue = text
        if let peak, peak >= 90 {
            let c = LittyAccent.danger.color(dark: dark)
            fanTempLabel.textColor = c
            fanTempPill.layer?.backgroundColor = c.withAlphaComponent(dark ? 0.16 : 0.12).cgColor
        } else if let peak, peak >= 80 {
            let c = LittyAccent.caution.color(dark: dark)
            fanTempLabel.textColor = c
            fanTempPill.layer?.backgroundColor = c.withAlphaComponent(dark ? 0.16 : 0.12).cgColor
        } else {
            fanTempLabel.textColor = .tertiaryLabelColor
            fanTempPill.layer?.backgroundColor = NSColor.clear.cgColor
        }
    }

    private func updateLidAwakeAura(active: Bool, dark: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        lidAuraLayer.frame = lidAwakeRowContainer.bounds
        if active {
            let amber = LittyAccent.caution.color(dark: dark)
            lidAuraLayer.colors = [
                amber.withAlphaComponent(dark ? 0.15 : 0.11).cgColor,
                amber.withAlphaComponent(dark ? 0.04 : 0.03).cgColor,
                NSColor.clear.cgColor,
            ]
            lidAwakeRowContainer.layer?.borderColor = amber.withAlphaComponent(dark ? 0.24 : 0.20).cgColor
        } else {
            lidAuraLayer.colors = nil
            lidAwakeRowContainer.layer?.borderColor = NSColor.clear.cgColor
        }
        CATransaction.commit()
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        let dark = LittyTheme.isDark(view.effectiveAppearance)
        updateLidAwakeAura(active: latestHardwareControl?.lidAwakeEnabled == true, dark: dark)
    }

    private func formatBatterySub(
        battery: BatterySnapshot,
        limitEnabled: Bool,
        limitPercent: Int
    ) -> String {
        let watts = battery.batteryPowerWatts
        let absW = Int(abs(watts).rounded())
        let loadW = Int(max(0, battery.systemLoadWatts).rounded())

        if !battery.isExternalConnected {
            return "-\(absW)W"
        }

        if limitEnabled {
            if !battery.isCharging || battery.chargePercent >= limitPercent {
                return "Holding \(loadW)W"
            }
            return "+\(absW)W → \(limitPercent)%"
        }

        if battery.isCharging {
            return "+\(absW)W"
        }
        return "\(loadW)W AC"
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
        let contentHeight = mainStack.fittingSize.height + 29
        let clamped = min(max(ceil(contentHeight), 260), 500)
        if abs(clamped - lastReportedHeight) > 1.0 {
            lastReportedHeight = clamped
            onPreferredHeightChanged?(clamped)
        }
    }
}

private final class PopoverRootView: NSVisualEffectView {
    var onOpenSettingsShortcut: (() -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if mods == [.command] && event.charactersIgnoringModifiers == "," {
            onOpenSettingsShortcut?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
