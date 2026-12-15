import AppKit
import LittyCore

/// Pure AppKit Settings window built on `LittyTheme` inset grouped cards
/// (macOS System Settings aesthetic, zero SwiftUI overhead).
final class SettingsWindowController: NSWindowController {
    private var config: AppConfig
    private let permissionManager: PermissionManager
    private let onUninstallHelper: () -> Void
    private let onConfigChanged: (AppConfig) -> Void

    private let menuBarPopup = NSPopUpButton()
    private let launchAtLoginSwitch = NSSwitch()
    private let launchAtLoginHint = NSTextField(labelWithString: "")

    private let axStatusPill = LittyStatusPill(text: "NOT GRANTED", accent: nil)
    private let screenStatusPill = LittyStatusPill(text: "NOT GRANTED", accent: nil)
    private let helperStatusPill = LittyStatusPill(text: "NOT GRANTED", accent: nil)
    private lazy var uninstallHelperBtn = LittyTactileButton(style: .compactPill(title: "Uninstall")) { [weak self] in
        self?.handleUninstallHelper()
    }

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
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 615),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "\(LittyChannel.currentMainBundle.displayName) Settings"
        window.titlebarAppearsTransparent = true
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
        NSApp.activate()
    }

    private func buildContent(in window: NSWindow) {
        let root = NSVisualEffectView(frame: window.contentLayoutRect)
        root.material = .windowBackground
        root.blendingMode = .behindWindow
        root.state = .active

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 14),
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -16),
        ])

        let header = buildBrandHeader()
        let generalHeader = LittySectionHeader(title: "GENERAL & MENU BAR")
        let generalCard = buildGeneralCard()
        let permsHeader = LittySectionHeader(title: "PERMISSIONS", trailing: "Requested only when opted in")
        let permsCard = buildPermissionsCard()
        let shortcutsHeader = LittySectionHeader(title: "KEYBOARD SHORTCUTS")
        let shortcutsCard = buildShortcutsCard()
        let safetyHeader = LittySectionHeader(title: "HARDWARE SAFETY CONTRACT", trailing: "Non-negotiable")
        let safetyCard = buildSafetyCard()

        for v in [header, generalHeader, generalCard, permsHeader, permsCard, shortcutsHeader, shortcutsCard, safetyHeader, safetyCard] {
            stack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        stack.setCustomSpacing(5, after: generalHeader)
        stack.setCustomSpacing(5, after: permsHeader)
        stack.setCustomSpacing(5, after: shortcutsHeader)
        stack.setCustomSpacing(5, after: safetyHeader)

        window.contentView = root
    }

    // MARK: - Grouped Cards

    private func buildBrandHeader() -> NSView {
        let mark = LittyBrandMarkView(size: 20)
        let title = NSTextField(labelWithString: LittyChannel.currentMainBundle.displayName)
        title.font = NSFont.systemFont(ofSize: 16, weight: .semibold)
        title.textColor = .labelColor

        let subtitle = NSTextField(labelWithString: "Raw, lightweight macOS utility · MIT License")
        subtitle.font = NSFont.systemFont(ofSize: 11)
        subtitle.textColor = .secondaryLabelColor

        let textStack = NSStackView(views: [title, subtitle])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1

        let row = NSStackView(views: [mark, textStack])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10
        return row
    }

    private func buildGeneralCard() -> NSView {
        let card = LittyCardView()
        let stack = makeCardStack(in: card)

        for mode in MenuBarDisplayMode.allCases {
            menuBarPopup.addItem(withTitle: mode.label)
            menuBarPopup.lastItem?.representedObject = mode.rawValue
        }
        if let idx = MenuBarDisplayMode.allCases.firstIndex(of: config.menuBarMode) {
            menuBarPopup.selectItem(at: idx)
        }
        menuBarPopup.controlSize = .small
        menuBarPopup.target = self
        menuBarPopup.action = #selector(menuBarModeChanged)

        let modeRow = makeLabeledRow(
            title: "Menu Bar Display",
            subtitle: "Icon Only runs at 0% idle CPU",
            control: menuBarPopup
        )

        launchAtLoginSwitch.controlSize = .small
        launchAtLoginSwitch.target = self
        launchAtLoginSwitch.action = #selector(launchAtLoginChanged)

        let loginRow = makeLabeledRow(
            title: "Launch at Login",
            subtitle: "Hardware overrides always start OFF",
            control: launchAtLoginSwitch
        )

        launchAtLoginHint.font = NSFont.systemFont(ofSize: 10.5)
        launchAtLoginHint.isHidden = true

        let sep = LittyHairlineDivider()
        for v in [modeRow, sep, loginRow, launchAtLoginHint] {
            stack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return card
    }

    private func buildPermissionsCard() -> NSView {
        let card = LittyCardView()
        let stack = makeCardStack(in: card)

        let axRow = makePermissionRow(
            title: "Accessibility",
            subtitle: "Window Tiling & Physical Clean Mode",
            pill: axStatusPill,
            buttons: [
                LittyTactileButton(style: .compactPill(title: "Open")) { [weak self] in
                    self?.permissionManager.openAccessibilitySettings()
                },
            ]
        )

        let screenRow = makePermissionRow(
            title: "Screen Recording",
            subtitle: "Screenshot Capture & Annotator",
            pill: screenStatusPill,
            buttons: [
                LittyTactileButton(style: .compactPill(title: "Open")) { [weak self] in
                    self?.permissionManager.openScreenRecordingSettings()
                },
            ]
        )

        let helperRow = makePermissionRow(
            title: "Privileged Helper",
            subtitle: "Battery Limit · Fan Control · Lid-Closed Awake",
            pill: helperStatusPill,
            buttons: [
                uninstallHelperBtn,
                LittyTactileButton(style: .compactPill(title: "Login Items")) { [weak self] in
                    self?.permissionManager.openLoginItemsSettings()
                },
            ]
        )

        let sep1 = LittyHairlineDivider()
        let sep2 = LittyHairlineDivider()
        for v in [axRow, sep1, screenRow, sep2, helperRow] {
            stack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return card
    }

    private func buildShortcutsCard() -> NSView {
        let card = LittyCardView()
        let stack = makeCardStack(in: card, spacing: 6)

        let items: [(String, String)] = [
            ("Window Halves / Quarters", "⌃⌥ ←→↑↓ / ↑← ↓→"),
            ("Window Fill & Restore", "⌃⌥ ↵"),
            ("Screenshot Area · Screen · Window", "⌘⇧2 · ⌘⇧1 · ⌘⇧6"),
            ("Annotator Tools & Weight", "V L A R D B · [ ]"),
            ("Annotator Copy / Save & Close", "Esc · ⌘S"),
            ("Clean Mode Unlock / Panic Exit", "Hold Esc 2.5s · ⌘⌥⌃ Esc"),
        ]

        for (idx, item) in items.enumerated() {
            if idx > 0 {
                let sep = LittyHairlineDivider()
                stack.addArrangedSubview(sep)
                sep.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            }
            let title = NSTextField(labelWithString: item.0)
            title.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
            title.textColor = .labelColor

            let keycap = LittyKeycapView(item.1)
            let spacer = NSView()
            spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

            let row = NSStackView(views: [title, spacer, keycap])
            row.orientation = .horizontal
            row.alignment = .centerY
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        return card
    }

    private func buildSafetyCard() -> NSView {
        let card = LittyCardView()
        let stack = makeCardStack(in: card, spacing: 4)

        let limits = config.safetyLimits
        let bullets = [
            String(
                format: "Universal dead-man's switch: quitting or crashing reverts ALL active overrides to Apple defaults within %.0fs (%.0fs for Manual Fans).",
                limits.overrideHeartbeatTimeoutSeconds,
                limits.fanHeartbeatTimeoutSeconds
            ),
            String(
                format: "Thermal & battery limits: Manual Fans revert at ≥ %.0f °C; Lid-Closed Awake stops at ≤ %d%% (unplugged), ≥ %.0f °C battery, or ≥ %.0f °C SoC.",
                limits.fanThermalCutoffC,
                limits.clamshellBatteryFloorPercent,
                limits.clamshellMaxBatteryTempC,
                limits.clamshellMaxSoCTempC
            ),
            "Boot crash recovery: stale sleep overrides are auto-cleared on next boot via ownership marker. Opt-in hardware controls are provided as-is under MIT.",
        ]

        for line in bullets {
            let label = NSTextField(wrappingLabelWithString: "• \(line)")
            label.font = NSFont.systemFont(ofSize: 11)
            label.textColor = .secondaryLabelColor
            label.preferredMaxLayoutWidth = 456
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            stack.addArrangedSubview(label)
            label.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        return card
    }

    // MARK: - State Sync & Actions

    private func refreshPermissions() {
        launchAtLoginSwitch.state = permissionManager.isLaunchAtLoginEnabled ? .on : .off
        let snap = permissionManager.currentSnapshot()
        updatePermissionPill(axStatusPill, state: snap.accessibility)
        updatePermissionPill(screenStatusPill, state: snap.screenRecording)
        updatePermissionPill(helperStatusPill, state: snap.privilegedHelper)
        uninstallHelperBtn.isHidden = (snap.privilegedHelper == .notGranted)
    }

    private func updatePermissionPill(_ pill: LittyStatusPill, state: PermissionState) {
        switch state {
        case .granted:
            pill.update(text: "GRANTED", accent: .nominal)
        case .requiresApproval:
            pill.update(text: "APPROVE", accent: .caution)
        case .notGranted:
            pill.update(text: "OFF", accent: nil)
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

    private func handleUninstallHelper() {
        onUninstallHelper()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.refreshPermissions()
        }
    }

    // MARK: - Helpers

    private func makeCardStack(in card: LittyCardView, spacing: CGFloat = 8) -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10),
        ])
        return stack
    }

    private func makeLabeledRow(title: String, subtitle: String, control: NSView) -> NSView {
        let t = NSTextField(labelWithString: title)
        t.font = LittyTheme.rowTitleFont
        let s = NSTextField(labelWithString: subtitle)
        s.font = NSFont.systemFont(ofSize: 10.5)
        s.textColor = .tertiaryLabelColor

        let textStack = NSStackView(views: [t, s])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [textStack, spacer, control])
        row.orientation = .horizontal
        row.alignment = .centerY
        return row
    }

    private func makePermissionRow(
        title: String,
        subtitle: String,
        pill: LittyStatusPill,
        buttons: [NSView]
    ) -> NSView {
        let t = NSTextField(labelWithString: title)
        t.font = LittyTheme.rowTitleFont
        let s = NSTextField(labelWithString: subtitle)
        s.font = NSFont.systemFont(ofSize: 10.5)
        s.textColor = .tertiaryLabelColor

        let textStack = NSStackView(views: [t, s])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [textStack, spacer, pill] + buttons)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        return row
    }
}
