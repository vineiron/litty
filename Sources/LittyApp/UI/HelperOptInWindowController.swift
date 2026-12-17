import AppKit
import LittyCore

final class HelperOptInWindowController: NSWindowController, NSWindowDelegate {
    private let safetyLimits: SafetyLimits
    private let onConfirm: () -> Void
    private let onDismiss: () -> Void
    private var didDismiss: Bool = false

    init(
        safetyLimits: SafetyLimits,
        onConfirm: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.safetyLimits = safetyLimits
        self.onConfirm = onConfirm
        self.onDismiss = onDismiss

        let window = OptInSheetWindow(
            contentRect: NSRect(x: 0, y: 0, width: 416, height: 326),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = ""
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false

        super.init(window: window)
        window.delegate = self
        window.onKeyAction = { [weak self] keyCode in
            if keyCode == 53 {
                self?.cancelAndClose()
                return true
            }
            if keyCode == 36 || keyCode == 76 {
                self?.confirmAndClose()
                return true
            }
            return false
        }
        buildContent(in: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func present() {
        guard let win = window else { return }
        centerOnActiveScreen(win)
        NSApp.activate()
        win.makeKeyAndOrderFront(nil)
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
        root.material = .popover
        root.blendingMode = .behindWindow
        root.state = .active

        let iconView = NSImageView()
        iconView.image = LittyTheme.makeBrandTemplateImage(pointSize: 22, accessibilityDescription: "Litty")
        iconView.contentTintColor = .labelColor
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 22),
            iconView.heightAnchor.constraint(equalToConstant: 22),
        ])

        let titleLabel = NSTextField(labelWithString: "Enable Hardware Controls")
        titleLabel.font = NSFont.systemFont(ofSize: 15.5, weight: .semibold)
        titleLabel.textColor = .labelColor

        let headerRow = NSStackView(views: [iconView, titleLabel])
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.spacing = 9

        let subtitle = NSTextField(wrappingLabelWithString: "Registers Litty’s optional background helper (SMAppService) to unlock direct AppleSMC and sleep controls.")
        subtitle.font = NSFont.systemFont(ofSize: 12)
        subtitle.textColor = .secondaryLabelColor
        subtitle.preferredMaxLayoutWidth = 376

        let card = LittyCardView(cornerRadius: 11)
        let cardStack = NSStackView()
        cardStack.orientation = .vertical
        cardStack.alignment = .leading
        cardStack.spacing = 9
        cardStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(cardStack)
        NSLayoutConstraint.activate([
            cardStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            cardStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            cardStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            cardStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
        ])

        let rows: [(String, String, String)] = [
            ("bolt.batteryblock", "Unlocks 3 Controls", "Battery Charge Limit (60–90%), Manual Fan RPM, and Lid-Closed Awake."),
            ("shield.checkered", "Automatic Safety Watchdogs", String(format: "Reverts all overrides on quit or within %.0fs if Litty crashes. Auto-cutoffs at ≥%.0f°C SoC, ≥%.0f°C battery, or ≤%d%% unplugged.", safetyLimits.overrideHeartbeatTimeoutSeconds, safetyLimits.fanThermalCutoffC, safetyLimits.clamshellMaxBatteryTempC, safetyLimits.clamshellBatteryFloorPercent)),
            ("arrow.uturn.backward.circle", "Removable Anytime", "Uninstall cleanly from Settings → General whenever you want."),
        ]

        for (idx, item) in rows.enumerated() {
            if idx > 0 {
                let sep = LittyHairlineDivider()
                cardStack.addArrangedSubview(sep)
                sep.widthAnchor.constraint(equalTo: cardStack.widthAnchor).isActive = true
            }
            let r = makeFeatureRow(symbol: item.0, title: item.1, detail: item.2)
            cardStack.addArrangedSubview(r)
            r.widthAnchor.constraint(equalTo: cardStack.widthAnchor).isActive = true
        }

        let mitNote = NSTextField(wrappingLabelWithString: "Hardware controls write low-level AppleSMC and pmset registers and are provided as-is under the MIT License without warranty. You use them at your own risk.")
        mitNote.font = NSFont.systemFont(ofSize: 10.5)
        mitNote.textColor = .tertiaryLabelColor
        mitNote.preferredMaxLayoutWidth = 376

        let cancelBtn = LittyTactileButton(style: .compactPill(title: "Not Now")) { [weak self] in
            self?.cancelAndClose()
        }
        let confirmBtn = LittyTactileButton(style: .primaryPill(title: "Enable Helper")) { [weak self] in
            self?.confirmAndClose()
        }

        let btnSpacer = NSView()
        btnSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let actionsRow = NSStackView(views: [btnSpacer, cancelBtn, confirmBtn])
        actionsRow.orientation = .horizontal
        actionsRow.alignment = .centerY
        actionsRow.spacing = 8

        let mainStack = NSStackView(views: [headerRow, subtitle, card, mitNote, actionsRow])
        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 12
        mainStack.setCustomSpacing(6, after: headerRow)
        mainStack.setCustomSpacing(10, after: card)
        mainStack.setCustomSpacing(14, after: mitNote)
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(mainStack)

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            mainStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            mainStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            mainStack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -18),
            card.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            actionsRow.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
        ])

        window.contentView = root
        root.layoutSubtreeIfNeeded()
        let contentHeight = max(ceil(mainStack.fittingSize.height) + 38, 330)
        window.setContentSize(NSSize(width: 416, height: contentHeight))
    }

    private func makeFeatureRow(symbol: String, title: String, detail: String) -> NSView {
        let icon = NSImageView()
        let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg)
        icon.contentTintColor = .secondaryLabelColor
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 18),
            icon.heightAnchor.constraint(equalToConstant: 18),
        ])

        let head = NSTextField(labelWithString: title)
        head.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        head.textColor = .labelColor

        let body = NSTextField(wrappingLabelWithString: detail)
        body.font = NSFont.systemFont(ofSize: 11)
        body.textColor = .secondaryLabelColor
        body.preferredMaxLayoutWidth = 320

        let textStack = NSStackView(views: [head, body])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2

        let row = NSStackView(views: [icon, textStack])
        row.orientation = .horizontal
        row.alignment = .top
        row.spacing = 9
        return row
    }

    func windowWillClose(_ notification: Notification) {
        notifyDismissIfNeeded()
    }

    private func notifyDismissIfNeeded() {
        guard !didDismiss else { return }
        didDismiss = true
        onDismiss()
    }

    private func confirmAndClose() {
        onConfirm()
        notifyDismissIfNeeded()
        window?.close()
    }

    private func cancelAndClose() {
        notifyDismissIfNeeded()
        window?.close()
    }
}

private final class OptInSheetWindow: NSWindow {
    var onKeyAction: ((UInt16) -> Bool)?

    override func keyDown(with event: NSEvent) {
        if onKeyAction?(event.keyCode) == true { return }
        super.keyDown(with: event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.keyCode == 53 && onKeyAction?(53) == true { return true }
        return super.performKeyEquivalent(with: event)
    }
}
