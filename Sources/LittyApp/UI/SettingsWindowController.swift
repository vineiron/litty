import AppKit
import LittyCore

/// Pure AppKit Settings window with lazy permission management & safety contract summary.
final class SettingsWindowController: NSWindowController {
    private var config: AppConfig
    private let permissionManager: PermissionManager
    private let onUninstallHelper: () -> Void
    private let onConfigChanged: (AppConfig) -> Void

    private let menuBarPopup = NSPopUpButton()
    private let launchAtLoginSwitch = NSSwitch()
    private let launchAtLoginHint = NSTextField(labelWithString: "")
    private let axStatusLabel = NSTextField(labelWithString: "—")
    private let screenStatusLabel = NSTextField(labelWithString: "—")
    private let helperStatusLabel = NSTextField(labelWithString: "—")
    private let uninstallHelperBtn = NSButton(title: "Uninstall", target: nil, action: nil)

    init(
        config: AppConfig,
        permissionManager: PermissionManager,
        onUninstallHelper: @escaping () -> Void,
        onConfigChanged: @escaping (AppConfig) -> Void
    ) {
        self.config = config
        self.permissionManager = permissionManager
        self.onUninstallHelper = onUninstallHelper
        self.onConfigChanged = onConfigChanged

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 530),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "\(LittyChannel.currentMainBundle.displayName) Settings"
        window.center()
        window.isReleasedWhenClosed = false

        super.init(window: window)
        buildContent(in: window)
        refreshPermissions()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func showAndRefresh() {
        refreshPermissions()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    private func buildContent(in window: NSWindow) {
        let root = NSView(frame: window.contentLayoutRect)

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -20),
        ])

        // General & Menu Bar
        stack.addArrangedSubview(makeHeader("General & Menu Bar"))
        for mode in MenuBarDisplayMode.allCases {
            menuBarPopup.addItem(withTitle: mode.label)
            menuBarPopup.lastItem?.representedObject = mode.rawValue
        }
        if let idx = MenuBarDisplayMode.allCases.firstIndex(of: config.menuBarMode) {
            menuBarPopup.selectItem(at: idx)
        }
        menuBarPopup.target = self
        menuBarPopup.action = #selector(menuBarModeChanged)

        let modeRow = makeLabeledRow("Display Style", control: menuBarPopup)
        stack.addArrangedSubview(modeRow)
        modeRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        launchAtLoginSwitch.controlSize = .small
        launchAtLoginSwitch.target = self
        launchAtLoginSwitch.action = #selector(launchAtLoginChanged)

        launchAtLoginHint.font = .systemFont(ofSize: 11)
        launchAtLoginHint.textColor = .secondaryLabelColor
        launchAtLoginHint.isHidden = true

        let loginRow = makeLabeledRow("Launch at Login (Hardware overrides always start OFF)", control: launchAtLoginSwitch)
        stack.addArrangedSubview(loginRow)
        loginRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        stack.addArrangedSubview(launchAtLoginHint)

        stack.addArrangedSubview(makeSeparator())

        // Lazy Permissions
        stack.addArrangedSubview(makeHeader("Permissions (Requested Only When Needed)"))
        let axRow = makePermissionRow(
            title: "Accessibility (Window Tiling & Clean Mode)",
            statusLabel: axStatusLabel,
            action: #selector(openAccessibility)
        )
        let screenRow = makePermissionRow(
            title: "Screen Recording (Screenshot & Annotator)",
            statusLabel: screenStatusLabel,
            action: #selector(openScreenRecording)
        )
        let helperRow = makeHelperPermissionRow(
            title: "Privileged Helper (Battery / Fans / Lid-Closed)",
            statusLabel: helperStatusLabel
        )
        for row in [axRow, screenRow, helperRow] {
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        stack.addArrangedSubview(makeSeparator())

        // Window Tiling Shortcuts Reference
        stack.addArrangedSubview(makeHeader("Shortcuts Reference"))
        let shortcutsNote = NSTextField(
            wrappingLabelWithString: "• Window Tiling: ⌃⌥ ←/→/↑/↓ (Halves) · ⌃⌥ ↑←/↑→/↓←/↓→ (Quarters) · ⌃⌥ ↵ (Fill / Restore)\n• Physical Clean Mode: Hold Esc for 2.5s to unlock (5 min failsafe auto-unlock)\n• Screenshot (Zero-AX Carbon Hotkeys): ⌘⇧2 Area · ⌘⇧1 Fullscreen · ⌘⇧6 Window\n• Annotator: V Select/Move · L Line · A Arrow · R Rect · D Draw · B Blur (or 1–6) · [/] Weight · ⌫ Delete · ⌘Z Undo · Esc Copy & Close · ⌘S Save & Close"
        )
        shortcutsNote.font = .systemFont(ofSize: 11.5)
        shortcutsNote.textColor = .secondaryLabelColor
        stack.addArrangedSubview(shortcutsNote)
        shortcutsNote.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        stack.addArrangedSubview(makeSeparator())

        // Safety Contract Summary
        stack.addArrangedSubview(makeHeader("Hardware Safety Contract (Non-Negotiable)"))
        let limits = config.safetyLimits
        let safetyNote = NSTextField(
            wrappingLabelWithString: String(
                format: "• Universal dead-man's switch: quitting or crashing reverts ALL active overrides (Fans, Battery Limit, Lid-Closed Awake) to Apple defaults within %.0fs (%.0fs for Manual Fans).\n• Thermal & battery ceilings: Manual Fans revert at ≥ %.0f °C; Lid-Closed Awake reverts at ≤ %d%% (unplugged), ≥ %.0f °C battery, or ≥ %.0f °C SoC.\n• Boot crash recovery: stale sleep overrides are auto-cleared on next boot via ownership marker.\n• Open-source MIT License: opt-in hardware controls are provided as-is without warranty.",
                limits.overrideHeartbeatTimeoutSeconds,
                limits.fanHeartbeatTimeoutSeconds,
                limits.fanThermalCutoffC,
                limits.clamshellBatteryFloorPercent,
                limits.clamshellMaxBatteryTempC,
                limits.clamshellMaxSoCTempC
            )
        )
        safetyNote.font = .systemFont(ofSize: 11.5)
        safetyNote.textColor = .secondaryLabelColor
        stack.addArrangedSubview(safetyNote)
        safetyNote.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        window.contentView = root
    }

    private func refreshPermissions() {
        launchAtLoginSwitch.state = permissionManager.isLaunchAtLoginEnabled ? .on : .off
        let snap = permissionManager.currentSnapshot()
        styleStatus(axStatusLabel, state: snap.accessibility)
        styleStatus(screenStatusLabel, state: snap.screenRecording)
        styleStatus(helperStatusLabel, state: snap.privilegedHelper)
        uninstallHelperBtn.isHidden = (snap.privilegedHelper == .notGranted)
    }

    @objc private func launchAtLoginChanged() {
        let desired = launchAtLoginSwitch.state == .on
        let res = permissionManager.setLaunchAtLogin(desired)
        launchAtLoginSwitch.state = permissionManager.isLaunchAtLoginEnabled ? .on : .off
        if let msg = res.message, !msg.isEmpty {
            launchAtLoginHint.stringValue = msg
            launchAtLoginHint.textColor = res.ok ? .systemOrange : .systemRed
            launchAtLoginHint.isHidden = false
        } else {
            launchAtLoginHint.isHidden = true
        }
    }

    private func styleStatus(_ label: NSTextField, state: PermissionState) {
        label.stringValue = state.label
        label.font = .systemFont(ofSize: 11, weight: .medium)
        label.textColor = switch state {
        case .granted: .systemGreen
        case .requiresApproval: .systemOrange
        case .notGranted: .secondaryLabelColor
        }
    }

    @objc private func menuBarModeChanged() {
        guard let raw = menuBarPopup.selectedItem?.representedObject as? String,
              let mode = MenuBarDisplayMode(rawValue: raw)
        else {
            return
        }
        config.menuBarMode = mode
        onConfigChanged(config)
    }

    @objc private func openAccessibility() {
        permissionManager.openAccessibilitySettings()
    }

    @objc private func openScreenRecording() {
        permissionManager.openScreenRecordingSettings()
    }

    @objc private func openLoginItems() {
        permissionManager.openLoginItemsSettings()
    }

    @objc private func handleUninstallHelper() {
        onUninstallHelper()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.refreshPermissions()
        }
    }

    // MARK: - Helpers

    private func makeHeader(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 12.5, weight: .semibold)
        return label
    }

    private func makeLabeledRow(_ title: String, control: NSView) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 12)
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [label, spacer, control])
        row.orientation = .horizontal
        row.alignment = .centerY
        return row
    }

    private func makeHelperPermissionRow(title: String, statusLabel: NSTextField) -> NSView {
        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 11.5)

        uninstallHelperBtn.bezelStyle = .rounded
        uninstallHelperBtn.controlSize = .small
        uninstallHelperBtn.target = self
        uninstallHelperBtn.action = #selector(handleUninstallHelper)

        let openBtn = NSButton(title: "Login Items", target: self, action: #selector(openLoginItems))
        openBtn.bezelStyle = .rounded
        openBtn.controlSize = .small

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [titleLabel, spacer, statusLabel, uninstallHelperBtn, openBtn])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        return row
    }

    private func makePermissionRow(title: String, statusLabel: NSTextField, action: Selector) -> NSView {
        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 11.5)

        let button = NSButton(title: "Open Settings", target: self, action: action)
        button.bezelStyle = .rounded
        button.controlSize = .small

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [titleLabel, spacer, statusLabel, button])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        return row
    }

    private func makeSeparator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        return box
    }
}
