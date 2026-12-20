import AppKit
import LittyCore

final class SettingsWindowController: NSWindowController {
    private let safetyLimits: SafetyLimits
    private let permissionManager: PermissionManager
    private let readHelperAvailability: () -> HelperAvailability
    private let readAutoCheckUpdates: () -> Bool
    private let onToggleAutoCheckUpdates: (Bool) -> Void
    private let readUpdateStatus: () -> UpdateStatus
    private let currentVersionString: String
    private let onCheckForUpdates: () -> Void
    private let onOpenUpdate: () -> Void
    private let onUninstallHelper: () -> Void

    private lazy var tabControl = LittySegmentedTabs(titles: ["General", "Shortcuts", "Safety"]) { [weak self] index in
        self?.selectTab(index, animated: true)
    }
    private let tabContainer = NSView()
    private var tabViews: [NSView] = []
    private var currentTabIndex: Int = 0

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
    private lazy var uninstallHelperBtn = LittyTactileButton(style: .compactPill(title: "Uninstall", hoverAccent: .danger)) { [weak self] in
        self?.handleUninstallHelper()
    }
    private nonisolated(unsafe) var windowKeyObserver: NSObjectProtocol?
    private nonisolated(unsafe) var appActiveObserver: NSObjectProtocol?

    deinit {
        if let obs = windowKeyObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        if let obs = appActiveObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    init(
        safetyLimits: SafetyLimits,
        permissionManager: PermissionManager,
        readHelperAvailability: @escaping () -> HelperAvailability,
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
        self.readHelperAvailability = readHelperAvailability
        self.readAutoCheckUpdates = readAutoCheckUpdates
        self.onToggleAutoCheckUpdates = onToggleAutoCheckUpdates
        self.readUpdateStatus = readUpdateStatus
        self.currentVersionString = currentVersionString
        self.onCheckForUpdates = onCheckForUpdates
        self.onOpenUpdate = onOpenUpdate
        self.onUninstallHelper = onUninstallHelper

        let window = SettingsWindow(
            contentRect: NSRect(x: 0, y: 0, width: 446, height: 436),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "\(LittyChannel.currentMainBundle.displayName) Settings"
        window.titlebarAppearsTransparent = true
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false

        super.init(window: window)
        window.onEscapeKey = { [weak self] in
            self?.window?.close()
            return true
        }
        buildContent(in: window)
        selectTab(0, animated: false)
        refreshState()

        windowKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshState()
            }
        }
        appActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.window?.isVisible == true else { return }
                self.refreshState()
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func showAndRefresh() {
        refreshState()
        fitWindowToCurrentTab(animated: false)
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

    func refreshState() {
        let dark = LittyTheme.isDark(window?.effectiveAppearance)
        let launchPresentation = LaunchAtLoginPresentation.resolve(status: permissionManager.launchAtLoginStatus)
        applyLaunchAtLoginPresentation(launchPresentation, dark: dark)
        refreshUpdateState()

        let snap = permissionManager.currentSnapshot()
        applyPermissionStatus(dot: axDot, label: axStatusLabel, state: snap.accessibility, grantedWord: "Granted", dark: dark)
        applyPermissionStatus(dot: screenDot, label: screenStatusLabel, state: snap.screenRecording, grantedWord: "Granted", dark: dark)
        applyHelperAvailabilityStatus(readHelperAvailability(), dark: dark)
    }

    func refreshUpdateState() {
        autoUpdatesSwitch.setOn(readAutoCheckUpdates(), animated: false)
        let dark = LittyTheme.isDark(window?.effectiveAppearance)
        switch readUpdateStatus() {
        case .idle:
            updateStatusLabel.stringValue = ""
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
        window.setFrameOrigin(NSPoint(
            x: round(visible.midX - size.width / 2),
            y: round(visible.midY - size.height / 2)
        ))
    }

    private func buildContent(in window: NSWindow) {
        let root = NSVisualEffectView(frame: window.contentLayoutRect)
        root.material = .windowBackground
        root.blendingMode = .behindWindow
        root.state = .active

        tabContainer.translatesAutoresizingMaskIntoConstraints = false

        let versionText = NSTextField(labelWithString: "v\(currentVersionString)")
        versionText.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        versionText.textColor = .tertiaryLabelColor

        let footerText = NSTextField(labelWithString: "Open Source (MIT)")
        footerText.font = NSFont.systemFont(ofSize: 11.5)
        footerText.textColor = .tertiaryLabelColor

        let githubBtn = LittyTactileButton(style: .plainText(title: "GitHub ↗")) {
            if let url = URL(string: "https://github.com/vineiron/litty") {
                NSWorkspace.shared.open(url)
            }
        }
        githubBtn.toolTip = "Open Litty source code on GitHub"

        let footerStack = NSStackView(views: [versionText, footerText, githubBtn])
        footerStack.orientation = .horizontal
        footerStack.alignment = .centerY
        footerStack.spacing = 8
        footerStack.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(tabControl)
        root.addSubview(tabContainer)
        root.addSubview(footerStack)

        NSLayoutConstraint.activate([
            tabControl.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
            tabControl.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            tabControl.widthAnchor.constraint(equalToConstant: 268),

            tabContainer.topAnchor.constraint(equalTo: tabControl.bottomAnchor, constant: 14),
            tabContainer.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            tabContainer.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            tabContainer.bottomAnchor.constraint(equalTo: footerStack.topAnchor, constant: -8),

            footerStack.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            footerStack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -10),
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
        wrapper.spacing = 6

        let appHeader = makeSectionHeader("App")
        let appCard = LittyCardView()
        let appStack = makeCardStack(in: appCard)

        launchAtLoginSwitch.setAccessibilityLabel("Launch at Login")
        launchAtLoginSwitch.onToggle = { [weak self] desired in
            self?.handleLaunchAtLogin(desired)
        }
        launchAtLoginHint.font = NSFont.systemFont(ofSize: 10.5)
        launchAtLoginHint.lineBreakMode = .byWordWrapping
        launchAtLoginHint.maximumNumberOfLines = 2
        launchAtLoginHint.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        launchAtLoginHint.isHidden = true

        autoUpdatesSwitch.setAccessibilityLabel("Check Updates Daily")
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

        let permHeader = makeSectionHeader("Permissions")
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
        let openLoginItemsBtn = LittyTactileButton(style: .compactPill(title: "Open")) { [weak self] in
            self?.permissionManager.openLoginItemsSettings()
        }
        openLoginItemsBtn.toolTip = "Open System Settings → Login Items"

        let pRow3 = makePermissionRow(
            dot: helperDot,
            title: "Hardware Helper",
            statusLabel: helperStatusLabel,
            buttons: [
                uninstallHelperBtn,
                openLoginItemsBtn,
            ]
        )
        let pSep1 = LittyHairlineDivider()
        let pSep2 = LittyHairlineDivider()
        for v in [pRow1, pSep1, pRow2, pSep2, pRow3] {
            permStack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: permStack.widthAnchor).isActive = true
        }

        for v in [appHeader, appCard, permHeader, permCard] {
            wrapper.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: wrapper.widthAnchor).isActive = true
        }
        wrapper.setCustomSpacing(13, after: appCard)
        return wrapper
    }

    private func buildShortcutsTab() -> NSView {
        typealias ShortcutRow = (title: String, hint: String?, tokens: [LittyKeycapClusterView.Token])

        func buildGroup(title: String, rows: [ShortcutRow]) -> (NSView, LittyCardView) {
            let header = makeSectionHeader(title)
            let card = LittyCardView()
            let stack = makeCardStack(in: card, spacing: 5.5, padY: 8)
            for (idx, item) in rows.enumerated() {
                if idx > 0 {
                    let sep = LittyHairlineDivider()
                    stack.addArrangedSubview(sep)
                    sep.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
                }
                let row = makeSimpleRow(
                    item.title,
                    hint: item.hint,
                    control: LittyKeycapClusterView(tokens: item.tokens)
                )
                stack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            }
            return (header, card)
        }

        let (tilingHeader, tilingCard) = buildGroup(
            title: "Window Tiling",
            rows: [
                ("Halves & Thirds", "repeat ←/→", [.key("⌃"), .key("⌥"), .text("arrow")]),
                ("Quarters", "hold or chain", [.key("⌃"), .key("⌥"), .text("2 arrows")]),
                ("Fill / Restore", nil, [.key("⌃"), .key("⌥"), .key("↵")]),
                ("Center Window", nil, [.key("⌃"), .key("⌥"), .key("C")]),
                ("Move to Display", nil, [.key("⌃"), .key("⌥"), .key("⌘"), .key("←"), .separator("/"), .key("→")]),
            ]
        )

        let (captureHeader, captureCard) = buildGroup(
            title: "Capture",
            rows: [
                ("Area", nil, [.key("⌘"), .key("⇧"), .key("2")]),
                ("Screen", nil, [.key("⌘"), .key("⇧"), .key("1")]),
                ("Text (OCR)", nil, [.key("⌃"), .key("⌥"), .key("⌘"), .key("O")]),
            ]
        )

        let (toolsHeader, toolsCard) = buildGroup(
            title: "Annotator & Clean Mode",
            rows: [
                ("Copy / Discard / Save", nil, [.key("↵"), .separator("/"), .key("Esc"), .separator("/"), .key("⌘"), .key("S")]),
                ("Clean Mode Unlock", nil, [.text("Hold"), .key("Esc"), .text("2.5s")]),
            ]
        )

        let wrapper = NSStackView()
        wrapper.orientation = .vertical
        wrapper.alignment = .leading
        wrapper.spacing = 6

        for v in [tilingHeader, tilingCard, captureHeader, captureCard, toolsHeader, toolsCard] {
            wrapper.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: wrapper.widthAnchor).isActive = true
        }
        wrapper.setCustomSpacing(11, after: tilingCard)
        wrapper.setCustomSpacing(11, after: captureCard)
        return wrapper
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
                    format: "Manual Fans auto-revert at ≥%.0f°C SoC. Lid-Closed Awake stops at ≤%d%% unplugged, ≥%.0f°C battery, or ≥%.0f°C SoC, and surfaces the reason in the popover.",
                    limits.fanThermalCutoffC,
                    limits.clamshellBatteryFloorPercent,
                    limits.clamshellMaxBatteryTempC,
                    limits.clamshellMaxSoCTempC
                )
            ),
            (
                "Standing Cap vs. Session Overrides",
                "Battery Charge Limit restores on launch when Litty runs and reverts on quit. Manual Fans and Lid-Closed Awake are strictly session-only and never auto-resume after a reboot."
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
            body.preferredMaxLayoutWidth = 384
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

    private func selectTab(_ index: Int, animated: Bool) {
        currentTabIndex = index
        for (i, view) in tabViews.enumerated() {
            view.isHidden = (i != index)
        }
        fitWindowToCurrentTab(animated: animated)
    }

    private func fitWindowToCurrentTab(animated: Bool) {
        guard let win = window, tabViews.indices.contains(currentTabIndex) else { return }
        let activeView = tabViews[currentTabIndex]
        activeView.layoutSubtreeIfNeeded()
        let contentH = max(340, ceil(activeView.fittingSize.height) + 100)
        let targetFrameSize = win.frameRect(forContentRect: NSRect(x: 0, y: 0, width: 446, height: contentH)).size
        var frame = win.frame
        let deltaH = targetFrameSize.height - frame.size.height
        guard abs(deltaH) > 1.0 else { return }
        frame.origin.y -= deltaH
        frame.size = targetFrameSize
        win.setFrame(frame, display: true, animate: animated && win.isVisible && !LittyTheme.shouldReduceMotion)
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

    private func applyHelperAvailabilityStatus(_ availability: HelperAvailability, dark: Bool) {
        switch availability {
        case .ready:
            helperDot.layer?.backgroundColor = LittyAccent.nominal.color(dark: dark).cgColor
            helperStatusLabel.stringValue = "Active"
            helperStatusLabel.textColor = .tertiaryLabelColor
            uninstallHelperBtn.isHidden = false
        case .verifying:
            helperDot.layer?.backgroundColor = NSColor.tertiaryLabelColor.withAlphaComponent(0.55).cgColor
            helperStatusLabel.stringValue = "Checking…"
            helperStatusLabel.textColor = .tertiaryLabelColor
            uninstallHelperBtn.isHidden = false
        case .requiresApproval:
            helperDot.layer?.backgroundColor = LittyAccent.caution.color(dark: dark).cgColor
            helperStatusLabel.stringValue = "Needs Approval"
            helperStatusLabel.textColor = LittyAccent.caution.color(dark: dark)
            uninstallHelperBtn.isHidden = false
        case .signingRequired(isRegisteredInLoginItems: true):
            helperDot.layer?.backgroundColor = LittyAccent.caution.color(dark: dark).cgColor
            helperStatusLabel.stringValue = "Blocked"
            helperStatusLabel.textColor = LittyAccent.caution.color(dark: dark)
            uninstallHelperBtn.isHidden = false
        case .signingRequired(isRegisteredInLoginItems: false):
            helperDot.layer?.backgroundColor = NSColor.tertiaryLabelColor.withAlphaComponent(0.55).cgColor
            helperStatusLabel.stringValue = "Needs Signing"
            helperStatusLabel.textColor = .tertiaryLabelColor
            uninstallHelperBtn.isHidden = true
        case .unreachable:
            helperDot.layer?.backgroundColor = LittyAccent.caution.color(dark: dark).cgColor
            helperStatusLabel.stringValue = "Unreachable"
            helperStatusLabel.textColor = LittyAccent.caution.color(dark: dark)
            uninstallHelperBtn.isHidden = false
        case .notInstalled:
            helperDot.layer?.backgroundColor = NSColor.tertiaryLabelColor.withAlphaComponent(0.55).cgColor
            helperStatusLabel.stringValue = "Off"
            helperStatusLabel.textColor = .tertiaryLabelColor
            uninstallHelperBtn.isHidden = true
        }
    }

    private func applyLaunchAtLoginPresentation(
        _ presentation: LaunchAtLoginPresentation,
        dark: Bool
    ) {
        let wasHidden = launchAtLoginHint.isHidden
        launchAtLoginSwitch.setOn(presentation.isSwitchOn, animated: false)
        if let msg = presentation.hintMessage, !msg.isEmpty {
            launchAtLoginHint.stringValue = msg
            launchAtLoginHint.textColor = switch presentation.hintTone {
            case .caution: LittyAccent.caution.color(dark: dark)
            case .danger: LittyAccent.danger.color(dark: dark)
            case nil: .secondaryLabelColor
            }
            launchAtLoginHint.isHidden = false
        } else {
            launchAtLoginHint.stringValue = ""
            launchAtLoginHint.isHidden = true
        }
        if wasHidden != launchAtLoginHint.isHidden, currentTabIndex == 0, window?.isVisible == true {
            fitWindowToCurrentTab(animated: true)
        }
    }

    private func handleLaunchAtLogin(_ desired: Bool) {
        let wasRequiresApproval = permissionManager.launchAtLoginStatus == .requiresApproval
        let presentation = permissionManager.setLaunchAtLogin(desired)
        let dark = LittyTheme.isDark(window?.effectiveAppearance)
        applyLaunchAtLoginPresentation(presentation, dark: dark)

        if desired && permissionManager.launchAtLoginStatus == .requiresApproval {
            if wasRequiresApproval {
                permissionManager.openLoginItemsSettings()
            }
            permissionManager.watchForGrant(
                timeoutSeconds: 90.0,
                check: { [weak self] in
                    self?.permissionManager.isLaunchAtLoginEnabled == true
                },
                onGranted: { [weak self] in
                    self?.refreshState()
                }
            )
        }
    }

    private func handleUninstallHelper() {
        onUninstallHelper()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.refreshState()
        }
    }

    private func makeCardStack(in card: LittyCardView, spacing: CGFloat = 8, padY: CGFloat = 10) -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: padY),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 13),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -13),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -padY),
        ])
        return stack
    }

    private func makeSectionHeader(_ title: String) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .secondaryLabelColor
        label.translatesAutoresizingMaskIntoConstraints = false

        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: container.topAnchor),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor),
        ])
        return container
    }

    private func makeSimpleRow(_ title: String, hint: String? = nil, control: NSView) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.font = LittyTheme.rowTitleFont
        label.textColor = .labelColor
        label.setContentCompressionResistancePriority(.required, for: .horizontal)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        var views: [NSView] = [label]
        if let hint {
            let hintLabel = NSTextField(labelWithString: hint)
            hintLabel.font = NSFont.systemFont(ofSize: 10.5, weight: .regular)
            hintLabel.textColor = .tertiaryLabelColor
            hintLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            views.append(hintLabel)
        }
        views.append(spacer)
        views.append(control)

        let row = NSStackView(views: views)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 7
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

private final class SettingsWindow: NSWindow {
    var onEscapeKey: (() -> Bool)?

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53, onEscapeKey?() == true { return }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        _ = onEscapeKey?()
    }
}
