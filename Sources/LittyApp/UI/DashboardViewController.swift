import AppKit
import LittyCore

/// Pure AppKit compact menu bar popover dashboard. Zero SwiftUI runtime overhead.
final class DashboardViewController: NSViewController {
    private let onToggleWindowTiling: (Bool) -> Void
    private let onToggleScreenshotHotkeys: (Bool) -> Void
    private let onCaptureScreenshot: (ScreenshotModule.CaptureKind) -> Void
    private let onStartCleanMode: () -> Void
    private let onOpenAccessibilitySettings: () -> Void
    private let onOpenSettings: () -> Void
    private let onQuit: () -> Void

    // Module controls
    private let windowTilingSwitch = NSSwitch()
    private let windowTilingHintLabel = makeSecondaryLabel()
    private let grantAXButton = NSButton(title: "Grant AX", target: nil, action: nil)
    private let screenshotHotkeysSwitch = NSSwitch()
    private let screenshotHintLabel = makeSecondaryLabel()

    // Battery labels
    private let batteryPctLabel = makeMetricLabel(size: 22, weight: .semibold)
    private let batteryStatusLabel = makeSecondaryLabel()
    private let batteryHealthValue = makeValueLabel()
    private let batteryPowerValue = makeValueLabel()
    private let batteryTempValue = makeValueLabel()
    private let batteryBackendValue = makeValueLabel()

    // Thermal & Fan labels
    private let cpuTempValue = makeValueLabel()
    private let gpuTempValue = makeValueLabel()
    private let fansStack = NSStackView()

    // Clamshell / Power labels
    private let lidStateValue = makeValueLabel()
    private let sleepStateValue = makeValueLabel()

    // Permissions summary
    private let permissionSummaryLabel = makeSecondaryLabel()

    init(
        onToggleWindowTiling: @escaping (Bool) -> Void,
        onToggleScreenshotHotkeys: @escaping (Bool) -> Void,
        onCaptureScreenshot: @escaping (ScreenshotModule.CaptureKind) -> Void,
        onStartCleanMode: @escaping () -> Void,
        onOpenAccessibilitySettings: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.onToggleWindowTiling = onToggleWindowTiling
        self.onToggleScreenshotHotkeys = onToggleScreenshotHotkeys
        self.onCaptureScreenshot = onCaptureScreenshot
        self.onStartCleanMode = onStartCleanMode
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
        let root = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 326, height: 575))
        root.material = .popover
        root.blendingMode = .behindWindow
        root.state = .active

        let mainStack = NSStackView()
        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 10
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(mainStack)

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: root.topAnchor, constant: 14),
            mainStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 14),
            mainStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -14),
            mainStack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -12),
        ])

        mainStack.addArrangedSubview(buildHeaderRow())
        mainStack.addArrangedSubview(makeDivider())
        mainStack.addArrangedSubview(buildModulesSection())
        mainStack.addArrangedSubview(makeDivider())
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
        screenshotHotkeysEnabled: Bool
    ) {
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

        cpuTempValue.stringValue = telemetry.thermals.cpuMaxC.map { String(format: "%.1f °C", $0) } ?? "—"
        gpuTempValue.stringValue = telemetry.thermals.gpuMaxC.map { String(format: "%.1f °C", $0) } ?? "—"

        rebuildFansList(telemetry: telemetry)

        if let clamshell = telemetry.clamshell {
            lidStateValue.stringValue = clamshell.isLidClosed ? "Closed" : "Open"
            sleepStateValue.stringValue = clamshell.isSleepDisabled ? "Disabled (Keep-Awake)" : "Normal"
        } else {
            lidStateValue.stringValue = "—"
            sleepStateValue.stringValue = "—"
        }

        if let permissions {
            let ax = permissions.accessibility == .granted ? "AX ✓" : "AX —"
            let sr = permissions.screenRecording == .granted ? "Screen ✓" : "Screen —"
            let hl = permissions.privilegedHelper == .granted ? "Helper ✓" : "Helper —"
            permissionSummaryLabel.stringValue = "Permissions: \(ax) · \(sr) · \(hl)"
        }
    }

    // MARK: - Section Builders

    private func buildHeaderRow() -> NSView {
        let title = NSTextField(labelWithString: "Litty")
        title.font = .systemFont(ofSize: 15, weight: .semibold)

        let badge = NSTextField(labelWithString: "v0.1 · M3")
        badge.font = .monospacedSystemFont(ofSize: 10, weight: .medium)
        badge.textColor = .secondaryLabelColor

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

        section.addArrangedSubview(makeSectionTitle("MODULES"))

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

        let row = NSStackView(views: [textStack, spacer, grantAXButton, windowTilingSwitch])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6

        section.addArrangedSubview(row)
        row.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true

        // Clean Mode Row
        let cleanTitle = NSTextField(labelWithString: "Physical Clean Mode")
        cleanTitle.font = .systemFont(ofSize: 12.5, weight: .medium)
        let cleanSub = Self.makeSecondaryLabel()
        cleanSub.stringValue = "Lock keys, trackpad & dark screen"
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
        cleanRow.spacing = 6

        section.addArrangedSubview(cleanRow)
        cleanRow.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true

        // Screenshot & Annotator Row + Quick Capture Buttons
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
        shotHeaderRow.spacing = 6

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

    private func buildBatterySection() -> NSView {
        let section = NSStackView()
        section.orientation = .vertical
        section.alignment = .leading
        section.spacing = 5

        let header = makeSectionTitle("BATTERY & POWER")
        section.addArrangedSubview(header)

        let topRow = NSStackView(views: [batteryPctLabel, batteryStatusLabel])
        topRow.orientation = .horizontal
        topRow.alignment = .firstBaseline
        topRow.spacing = 8
        section.addArrangedSubview(topRow)

        section.addArrangedSubview(makeKeyValueRow("Health", valueLabel: batteryHealthValue))
        section.addArrangedSubview(makeKeyValueRow("Power", valueLabel: batteryPowerValue))
        section.addArrangedSubview(makeKeyValueRow("Battery Temp", valueLabel: batteryTempValue))
        section.addArrangedSubview(makeKeyValueRow("SMC Backend", valueLabel: batteryBackendValue))

        for v in section.arrangedSubviews {
            v.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true
        }
        return section
    }

    private func buildThermalFanSection() -> NSView {
        let section = NSStackView()
        section.orientation = .vertical
        section.alignment = .leading
        section.spacing = 5

        section.addArrangedSubview(makeSectionTitle("THERMALS & FANS"))
        section.addArrangedSubview(makeKeyValueRow("CPU Peak", valueLabel: cpuTempValue))
        section.addArrangedSubview(makeKeyValueRow("GPU Peak", valueLabel: gpuTempValue))

        fansStack.orientation = .vertical
        fansStack.alignment = .leading
        fansStack.spacing = 4
        section.addArrangedSubview(fansStack)

        for v in section.arrangedSubviews {
            v.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true
        }
        return section
    }

    private func buildPowerLidSection() -> NSView {
        let section = NSStackView()
        section.orientation = .vertical
        section.alignment = .leading
        section.spacing = 5

        section.addArrangedSubview(makeSectionTitle("CLAMSHELL & SLEEP"))
        section.addArrangedSubview(makeKeyValueRow("Lid State", valueLabel: lidStateValue))
        section.addArrangedSubview(makeKeyValueRow("System Sleep", valueLabel: sleepStateValue))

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
