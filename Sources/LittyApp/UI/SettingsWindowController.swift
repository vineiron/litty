import AppKit
import LittyCore

final class SettingsWindowController: NSWindowController {
    private var config: AppConfig
    private let permissionManager: PermissionManager
    private let onToggleScreenshotHotkeys: (Bool) -> Void
    private let onUninstallHelper: () -> Void
    private let onConfigChanged: (AppConfig) -> Void

    private let tabControl = NSSegmentedControl()
    private let tabContainer = NSView()
    private var tabViews: [NSView] = []

    private let menuBarPopup = NSPopUpButton()
    private let screenshotHotkeysSwitch = NSSwitch()
    private let launchAtLoginSwitch = NSSwitch()
    private let launchAtLoginHint = NSTextField(labelWithString: "")

    private let axDot = NSView()
    private let screenDot = NSView()
    private let helperDot = NSView()
    private lazy var uninstallHelperBtn = LittyTactileButton(style: .compactPill(title: "Uninstall")) { [weak self] in
        self?.handleUninstallHelper()
    }

    init(
        config: AppConfig,
        permissionManager: PermissionManager,
        onToggleScreenshotHotkeys: @escaping (Bool) -> Void,
        onUninstallHelper: @escaping () -> Void,
        onConfigChanged: @escaping (AppConfig) -> Void
    ) {
        self.config = config
        self.permissionManager = permissionManager
        self.onToggleScreenshotHotkeys = onToggleScreenshotHotkeys
        self.onUninstallHelper = onUninstallHelper
        self.onConfigChanged = onConfigChanged

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 430, height: 356),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "\(LittyChannel.currentMainBundle.displayName) Settings"
        window.titlebarAppearsTransparent = true
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false

        super.init(window: window)
        buildContent(in: window)
        selectTab(0)
        refreshState()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func updateConfig(_ updated: AppConfig) {
        self.config = updated
        refreshState()
    }

    func showAndRefresh() {
        refreshState()
        if let win = window {
            if !win.isOnActiveSpace {
                win.orderOut(nil)
            }
            if !win.isVisible {
                centerOnActiveScreen(win)
            }
            NSApp.activate()
            win.makeKeyAndOrderFront(nil)
        }
    }

    private func centerOnActiveScreen(_ window: NSWindow) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let visible = screen?.visibleFrame else {
            window.center()
            return
        }
        let size = window.frame.size
        let origin = NSPoint(
            x: round(visible.midX - size.width / 2),
            y: round(visible.midY - size.height / 2)
        )
        window.setFrameOrigin(origin)
    }

    private func buildContent(in window: NSWindow) {
        let root = NSVisualEffectView(frame: window.contentLayoutRect)
        root.material = .windowBackground
        root.blendingMode = .behindWindow
        root.state = .active

        tabControl.segmentCount = 3
        tabControl.setLabel("General", forSegment: 0)
        tabControl.setLabel("Shortcuts", forSegment: 1)
        tabControl.setLabel("Safety", forSegment: 2)
        tabControl.trackingMode = .selectOne
        tabControl.segmentStyle = .rounded
        tabControl.controlSize = .regular
        tabControl.selectedSegment = 0
        tabControl.target = self
        tabControl.action = #selector(tabChanged)
        tabControl.translatesAutoresizingMaskIntoConstraints = false

        tabContainer.translatesAutoresizingMaskIntoConstraints = false

        let footerLabel = NSTextField(
            labelWithString: "\(LittyChannel.currentMainBundle.displayName) v0.1 · Open Source (MIT)"
        )
        footerLabel.font = NSFont.systemFont(ofSize: 10.5)
        footerLabel.textColor = .tertiaryLabelColor
        footerLabel.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(tabControl)
        root.addSubview(tabContainer)
        root.addSubview(footerLabel)

        NSLayoutConstraint.activate([
            tabControl.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
            tabControl.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            tabControl.widthAnchor.constraint(equalToConstant: 264),

            tabContainer.topAnchor.constraint(equalTo: tabControl.bottomAnchor, constant: 14),
            tabContainer.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            tabContainer.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            tabContainer.bottomAnchor.constraint(equalTo: footerLabel.topAnchor, constant: -10),

            footerLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            footerLabel.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -12),
        ])

        tabViews = [
            buildGeneralTab(),
            buildShortcutsTab(),
            buildSafetyTab(),
        ]
        for view in tabViews {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.isHidden = true
            tabContainer.addSubview(view)
            NSLayoutConstraint.activate([
                view.topAnchor.constraint(equalTo: tabContainer.topAnchor),
                view.leadingAnchor.constraint(equalTo: tabContainer.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: tabContainer.trailingAnchor),
                view.bottomAnchor.constraint(lessThanOrEqualTo: tabContainer.bottomAnchor),
            ])
        }

        window.contentView = root
    }

    private func buildGeneralTab() -> NSView {
        let wrapper = NSStackView()
        wrapper.orientation = .vertical
        wrapper.alignment = .leading
        wrapper.spacing = 12

        let appCard = LittyCardView()
        let appStack = makeCardStack(in: appCard)

        for mode in MenuBarDisplayMode.allCases {
            menuBarPopup.addItem(withTitle: mode.label)
            menuBarPopup.lastItem?.representedObject = mode.rawValue
        }
        menuBarPopup.controlSize = .small
        menuBarPopup.target = self
        menuBarPopup.action = #selector(menuBarModeChanged)

        screenshotHotkeysSwitch.controlSize = .small
        screenshotHotkeysSwitch.target = self
        screenshotHotkeysSwitch.action = #selector(screenshotHotkeysChanged)

        launchAtLoginSwitch.controlSize = .small
        launchAtLoginSwitch.target = self
        launchAtLoginSwitch.action = #selector(launchAtLoginChanged)

        launchAtLoginHint.font = NSFont.systemFont(ofSize: 10.5)
        launchAtLoginHint.isHidden = true

        let row1 = makeSimpleRow("Menu Bar", control: menuBarPopup)
        let row2 = makeSimpleRow("Capture Hotkeys", control: screenshotHotkeysSwitch)
        let row3 = makeSimpleRow("Launch at Login", control: launchAtLoginSwitch)
        let sep1 = LittyHairlineDivider()
        let sep2 = LittyHairlineDivider()

        for v in [row1, sep1, row2, sep2, row3, launchAtLoginHint] {
            appStack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: appStack.widthAnchor).isActive = true
        }

        let permCard = LittyCardView()
        let permStack = makeCardStack(in: permCard)

        let pRow1 = makePermissionRow(
            dot: axDot,
            title: "Accessibility",
            buttons: [
                LittyTactileButton(style: .compactPill(title: "Open")) { [weak self] in
                    self?.permissionManager.openAccessibilitySettings()
                },
            ]
        )
        let pRow2 = makePermissionRow(
            dot: screenDot,
            title: "Screen Recording",
            buttons: [
                LittyTactileButton(style: .compactPill(title: "Open")) { [weak self] in
                    self?.permissionManager.openScreenRecordingSettings()
                },
            ]
        )
        let pRow3 = makePermissionRow(
            dot: helperDot,
            title: "Hardware Helper",
            buttons: [
                uninstallHelperBtn,
                LittyTactileButton(style: .compactPill(title: "Login Items")) { [weak self] in
                    self?.permissionManager.openLoginItemsSettings()
                },
            ]
        )
        let pSep1 = LittyHairlineDivider()
        let pSep2 = LittyHairlineDivider()
        for v in [pRow1, pSep1, pRow2, pSep2, pRow3] {
            permStack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: permStack.widthAnchor).isActive = true
        }

        for v in [appCard, permCard] {
            wrapper.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: wrapper.widthAnchor).isActive = true
        }
        return wrapper
    }

    private func buildShortcutsTab() -> NSView {
        let card = LittyCardView()
        let stack = makeCardStack(in: card, spacing: 7)

        let items: [(String, String)] = [
            ("Tile Halves / Quarters", "⌃ ⌥ Arrows"),
            ("Fill & Restore Window", "⌃ ⌥ ↵"),
            ("Capture Area", "⌘ ⇧ 2"),
            ("Capture Screen", "⌘ ⇧ 1"),
            ("Capture Text (OCR)", "⌃ ⌥ ⌘ O"),
            ("Annotator Tools", "V L A R D B · [ ]"),
            ("Annotator Copy / Save", "Esc · ⌘ S"),
            ("Clean Mode Unlock", "Hold Esc (2.5s)"),
        ]

        for (idx, item) in items.enumerated() {
            if idx > 0 {
                let sep = LittyHairlineDivider()
                stack.addArrangedSubview(sep)
                sep.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            }
            let title = NSTextField(labelWithString: item.0)
            title.font = LittyTheme.rowTitleFont
            title.textColor = .labelColor

            let key = NSTextField(labelWithString: item.1)
            key.font = LittyTheme.shortcutFont
            key.textColor = .secondaryLabelColor
            key.alignment = .right

            let spacer = NSView()
            spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

            let row = NSStackView(views: [title, spacer, key])
            row.orientation = .horizontal
            row.alignment = .centerY
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return card
    }

    private func buildSafetyTab() -> NSView {
        let card = LittyCardView()
        let stack = makeCardStack(in: card, spacing: 10)
        let limits = config.safetyLimits

        let rules: [(String, String)] = [
            (
                "Dead-Man's Switch",
                String(
                    format: "Quitting Litty immediately reverts all overrides. If Litty crashes, all overrides revert to Apple defaults within %.0fs (%.0fs for Manual Fans).",
                    limits.overrideHeartbeatTimeoutSeconds,
                    limits.fanHeartbeatTimeoutSeconds
                )
            ),
            (
                "Thermal & Battery Cutoffs",
                String(
                    format: "Manual Fans auto-revert at ≥%.0f°C SoC. Lid-Closed Awake stops at ≤%d%% unplugged, ≥%.0f°C battery, or ≥%.0f°C SoC.",
                    limits.fanThermalCutoffC,
                    limits.clamshellBatteryFloorPercent,
                    limits.clamshellMaxBatteryTempC,
                    limits.clamshellMaxSoCTempC
                )
            ),
            (
                "Boot Recovery & MIT License",
                "Stale sleep overrides after a hard power-cut auto-clear on next boot via ownership marker. Hardware controls are opt-in and provided as-is under MIT."
            ),
        ]

        for (idx, rule) in rules.enumerated() {
            if idx > 0 {
                let sep = LittyHairlineDivider()
                stack.addArrangedSubview(sep)
                sep.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            }
            let head = NSTextField(labelWithString: rule.0)
            head.font = LittyTheme.blockTitleFont
            head.textColor = .labelColor

            let body = NSTextField(wrappingLabelWithString: rule.1)
            body.font = NSFont.systemFont(ofSize: 11.5)
            body.textColor = .secondaryLabelColor
            body.preferredMaxLayoutWidth = 368
            body.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

            let group = NSStackView(views: [head, body])
            group.orientation = .vertical
            group.alignment = .leading
            group.spacing = 3
            stack.addArrangedSubview(group)
            group.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            body.widthAnchor.constraint(equalTo: group.widthAnchor).isActive = true
        }

        return card
    }

    @objc private func tabChanged() {
        selectTab(tabControl.selectedSegment)
    }

    private func selectTab(_ index: Int) {
        for (i, view) in tabViews.enumerated() {
            view.isHidden = (i != index)
        }
    }

    private func refreshState() {
        if let idx = MenuBarDisplayMode.allCases.firstIndex(of: config.menuBarMode) {
            menuBarPopup.selectItem(at: idx)
        }
        screenshotHotkeysSwitch.state = config.screenshotEnabled ? .on : .off
        launchAtLoginSwitch.state = permissionManager.isLaunchAtLoginEnabled ? .on : .off

        let snap = permissionManager.currentSnapshot()
        let dark = LittyTheme.isDark(window?.effectiveAppearance)
        applyDot(axDot, state: snap.accessibility, dark: dark)
        applyDot(screenDot, state: snap.screenRecording, dark: dark)
        applyDot(helperDot, state: snap.privilegedHelper, dark: dark)
        uninstallHelperBtn.isHidden = (snap.privilegedHelper == .notGranted)
    }

    private func applyDot(_ dot: NSView, state: PermissionState, dark: Bool) {
        let color: NSColor = switch state {
        case .granted: LittyAccent.nominal.color(dark: dark)
        case .requiresApproval: LittyAccent.caution.color(dark: dark)
        case .notGranted: NSColor.tertiaryLabelColor.withAlphaComponent(0.55)
        }
        dot.layer?.backgroundColor = color.cgColor
    }

    @objc private func menuBarModeChanged() {
        guard let raw = menuBarPopup.selectedItem?.representedObject as? String,
              let mode = MenuBarDisplayMode(rawValue: raw)
        else { return }
        config.menuBarMode = mode
        onConfigChanged(config)
    }

    @objc private func screenshotHotkeysChanged() {
        let enabled = (screenshotHotkeysSwitch.state == .on)
        config.screenshotEnabled = enabled
        onToggleScreenshotHotkeys(enabled)
    }

    @objc private func launchAtLoginChanged() {
        let desired = (launchAtLoginSwitch.state == .on)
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

    private func handleUninstallHelper() {
        onUninstallHelper()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.refreshState()
        }
    }

    private func makeCardStack(in card: LittyCardView, spacing: CGFloat = 8) -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 11),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 13),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -13),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -11),
        ])
        return stack
    }

    private func makeSimpleRow(_ title: String, control: NSView) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.font = LittyTheme.rowTitleFont
        label.textColor = .labelColor
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [label, spacer, control])
        row.orientation = .horizontal
        row.alignment = .centerY
        return row
    }

    private func makePermissionRow(dot: NSView, title: String, buttons: [NSView]) -> NSView {
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3
        dot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: 6),
            dot.heightAnchor.constraint(equalToConstant: 6),
        ])

        let label = NSTextField(labelWithString: title)
        label.font = LittyTheme.rowTitleFont
        label.textColor = .labelColor

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [dot, label, spacer] + buttons)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 7
        return row
    }
}
