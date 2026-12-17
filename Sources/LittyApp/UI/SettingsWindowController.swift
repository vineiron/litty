import AppKit
import LittyCore

final class SettingsWindowController: NSWindowController {
    private let safetyLimits: SafetyLimits
    private let permissionManager: PermissionManager
    private let readAutoCheckUpdates: () -> Bool
    private let onToggleAutoCheckUpdates: (Bool) -> Void
    private let readUpdateStatus: () -> UpdateStatus
    private let currentVersionString: String
    private let onCheckForUpdates: () -> Void
    private let onOpenUpdate: () -> Void
    private let onUninstallHelper: () -> Void

    private lazy var tabControl = LittySegmentedTabs(titles: ["General", "Shortcuts", "Safety"]) { [weak self] index in
        self?.selectTab(index)
    }
    private let tabContainer = NSView()
    private var tabViews: [NSView] = []

    private let launchAtLoginSwitch = LittySwitch()
    private let launchAtLoginHint = NSTextField(labelWithString: "")
    private let autoUpdatesSwitch = LittySwitch()
    private let updateStatusLabel = NSTextField(labelWithString: "")
    private lazy var updateActionBtn = LittyTactileButton(style: .compactPill(title: "Check Now")) { [weak self] in
        self?.handleUpdateAction()
    }

    private let axDot = NSView()
    private let axStatusLabel = NSTextField(labelWithString: "")
    private let screenDot = NSView()
    private let screenStatusLabel = NSTextField(labelWithString: "")
    private let helperDot = NSView()
    private let helperStatusLabel = NSTextField(labelWithString: "")
    private lazy var uninstallHelperBtn = LittyTactileButton(style: .compactPill(title: "Uninstall")) { [weak self] in
        self?.handleUninstallHelper()
    }

    init(
        safetyLimits: SafetyLimits,
        permissionManager: PermissionManager,
        readAutoCheckUpdates: @escaping () -> Bool,
        onToggleAutoCheckUpdates: @escaping (Bool) -> Void,
        readUpdateStatus: @escaping () -> UpdateStatus,
        currentVersionString: String,
        onCheckForUpdates: @escaping () -> Void,
        onOpenUpdate: @escaping () -> Void,
        onUninstallHelper: @escaping () -> Void
    ) {
        self.safetyLimits = safetyLimits
        self.permissionManager = permissionManager
        self.readAutoCheckUpdates = readAutoCheckUpdates
        self.onToggleAutoCheckUpdates = onToggleAutoCheckUpdates
        self.readUpdateStatus = readUpdateStatus
        self.currentVersionString = currentVersionString
        self.onCheckForUpdates = onCheckForUpdates
        self.onOpenUpdate = onOpenUpdate
        self.onUninstallHelper = onUninstallHelper

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 430, height: 386),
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

        tabContainer.translatesAutoresizingMaskIntoConstraints = false

        let footerLabel = NSTextField(
            labelWithString: "\(LittyChannel.currentMainBundle.displayName) v\(currentVersionString), Open Source (MIT)"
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

        launchAtLoginSwitch.onToggle = { [weak self] desired in
            self?.handleLaunchAtLogin(desired)
        }

        launchAtLoginHint.font = NSFont.systemFont(ofSize: 10.5)
        launchAtLoginHint.isHidden = true

        autoUpdatesSwitch.onToggle = { [weak self] desired in
            self?.onToggleAutoCheckUpdates(desired)
        }

        updateStatusLabel.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        updateStatusLabel.textColor = .tertiaryLabelColor
        updateStatusLabel.alignment = .right

        let launchRow = makeSimpleRow("Launch at Login", control: launchAtLoginSwitch)
        let appSep1 = LittyHairlineDivider()
        let autoUpdateRow = makeSimpleRow("Check Updates Daily", control: autoUpdatesSwitch)
        let appSep2 = LittyHairlineDivider()
        let updateTitle = NSTextField(labelWithString: "Updates")
        updateTitle.font = LittyTheme.rowTitleFont
        updateTitle.textColor = .labelColor
        let updateSpacer = NSView()
        updateSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let updateRow = NSStackView(views: [updateTitle, updateSpacer, updateStatusLabel, updateActionBtn])
        updateRow.orientation = .horizontal
        updateRow.alignment = .centerY
        updateRow.spacing = 8

        for v in [launchRow, launchAtLoginHint, appSep1, autoUpdateRow, appSep2, updateRow] {
            appStack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: appStack.widthAnchor).isActive = true
        }

        let permCard = LittyCardView()
        let permStack = makeCardStack(in: permCard)

        let pRow1 = makePermissionRow(
            dot: axDot,
            title: "Accessibility",
            statusLabel: axStatusLabel,
            buttons: [
                LittyTactileButton(style: .compactPill(title: "Open")) { [weak self] in
                    self?.permissionManager.openAccessibilitySettings()
                },
            ]
        )
        let pRow2 = makePermissionRow(
            dot: screenDot,
            title: "Screen Recording",
            statusLabel: screenStatusLabel,
            buttons: [
                LittyTactileButton(style: .compactPill(title: "Open")) { [weak self] in
                    self?.permissionManager.openScreenRecordingSettings()
                },
            ]
        )
        let pRow3 = makePermissionRow(
            dot: helperDot,
            title: "Hardware Helper",
            statusLabel: helperStatusLabel,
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
            ("Annotator Tools", "V L A R D B T C, [ ]"),
            ("Annotator Copy / Save", "Esc, ⌘ S"),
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
        let limits = safetyLimits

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

    private func selectTab(_ index: Int) {
        for (i, view) in tabViews.enumerated() {
            view.isHidden = (i != index)
        }
    }

    func refreshUpdateState() {
        autoUpdatesSwitch.setOn(readAutoCheckUpdates(), animated: false)
        let dark = LittyTheme.isDark(window?.effectiveAppearance)
        switch readUpdateStatus() {
        case .idle:
            updateStatusLabel.stringValue = "v\(currentVersionString)"
            updateStatusLabel.textColor = .tertiaryLabelColor
            updateActionBtn.titleText = "Check Now"
            updateActionBtn.isEnabled = true
        case .checking:
            updateStatusLabel.stringValue = ""
            updateStatusLabel.textColor = .secondaryLabelColor
            updateActionBtn.titleText = "Checking…"
            updateActionBtn.isEnabled = false
        case .upToDate:
            updateStatusLabel.stringValue = "Up to date"
            updateStatusLabel.textColor = .tertiaryLabelColor
            updateActionBtn.titleText = "Check Now"
            updateActionBtn.isEnabled = true
        case .checkedRecently:
            updateStatusLabel.stringValue = "Checked just now"
            updateStatusLabel.textColor = .secondaryLabelColor
            updateActionBtn.titleText = "Check Now"
            updateActionBtn.isEnabled = true
        case let .available(version, _):
            updateStatusLabel.stringValue = "v\(version) available"
            updateStatusLabel.textColor = LittyAccent.caution.color(dark: dark)
            updateActionBtn.titleText = "Download ↗"
            updateActionBtn.isEnabled = true
        case let .failed(reason):
            updateStatusLabel.stringValue = reason
            updateStatusLabel.textColor = .tertiaryLabelColor
            updateActionBtn.titleText = "Retry"
            updateActionBtn.isEnabled = true
        }
    }

    private func handleUpdateAction() {
        switch readUpdateStatus() {
        case .checking:
            return
        case .available:
            onOpenUpdate()
        case .idle, .upToDate, .checkedRecently, .failed:
            onCheckForUpdates()
        }
    }

    private func refreshState() {
        launchAtLoginSwitch.setOn(permissionManager.isLaunchAtLoginEnabled, animated: false)
        refreshUpdateState()

        let snap = permissionManager.currentSnapshot()
        let dark = LittyTheme.isDark(window?.effectiveAppearance)
        applyPermissionStatus(dot: axDot, label: axStatusLabel, state: snap.accessibility, grantedWord: "Granted", dark: dark)
        applyPermissionStatus(dot: screenDot, label: screenStatusLabel, state: snap.screenRecording, grantedWord: "Granted", dark: dark)
        applyPermissionStatus(dot: helperDot, label: helperStatusLabel, state: snap.privilegedHelper, grantedWord: "Active", dark: dark)
        uninstallHelperBtn.isHidden = (snap.privilegedHelper == .notGranted)
    }

    private func applyPermissionStatus(
        dot: NSView,
        label: NSTextField,
        state: PermissionState,
        grantedWord: String,
        dark: Bool
    ) {
        switch state {
        case .granted:
            dot.layer?.backgroundColor = LittyAccent.nominal.color(dark: dark).cgColor
            label.stringValue = grantedWord
            label.textColor = .tertiaryLabelColor
        case .requiresApproval:
            dot.layer?.backgroundColor = LittyAccent.caution.color(dark: dark).cgColor
            label.stringValue = "Needs Approval"
            label.textColor = LittyAccent.caution.color(dark: dark)
        case .notGranted:
            dot.layer?.backgroundColor = NSColor.tertiaryLabelColor.withAlphaComponent(0.55).cgColor
            label.stringValue = "Off"
            label.textColor = .tertiaryLabelColor
        }
    }

    private func handleLaunchAtLogin(_ desired: Bool) {
        let res = permissionManager.setLaunchAtLogin(desired)
        launchAtLoginSwitch.setOn(permissionManager.isLaunchAtLoginEnabled, animated: false)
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

    private func makePermissionRow(
        dot: NSView,
        title: String,
        statusLabel: NSTextField,
        buttons: [NSView]
    ) -> NSView {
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

        statusLabel.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        statusLabel.alignment = .right

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [dot, label, spacer, statusLabel] + buttons)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 7
        return row
    }
}
