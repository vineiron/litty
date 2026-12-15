import AppKit

/// Pure-black borderless overlay covering a single display for dust inspection.
/// Minimal monochrome HUD: centered I-1 gauge ring + "Hold Esc" (zero countdown, zero filler).
final class CleanOverlayWindow: NSWindow {
    private let hudView: CleanModeHUDView?

    init(screen: NSScreen, showHUD: Bool) {
        let hud = showHUD ? CleanModeHUDView(frame: NSRect(origin: .zero, size: screen.frame.size)) : nil
        self.hudView = hud

        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        setFrame(screen.frame, display: true)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .black
        isOpaque = true
        hasShadow = false
        ignoresMouseEvents = false
        isReleasedWhenClosed = false

        if let hud {
            contentView = hud
        } else {
            let blank = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
            blank.wantsLayer = true
            blank.layer?.backgroundColor = NSColor.black.cgColor
            contentView = blank
        }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    func update(unlockProgress: Double) {
        hudView?.update(progress: unlockProgress)
    }
}

private final class CleanModeHUDView: NSView {
    private let ringView = BrandUnlockGaugeView()
    private let instructionLabel = NSTextField(labelWithString: "Hold Esc")
    private let panicHintLabel = NSTextField(labelWithString: "⌘ ⌥ ⌃ Esc")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        setupLayout()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    private func setupLayout() {
        ringView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            ringView.widthAnchor.constraint(equalToConstant: 72),
            ringView.heightAnchor.constraint(equalToConstant: 72),
        ])

        instructionLabel.font = .systemFont(ofSize: 13.5, weight: .medium)
        instructionLabel.textColor = NSColor.white.withAlphaComponent(0.55)
        instructionLabel.alignment = .center

        panicHintLabel.font = LittyTheme.shortcutFont
        panicHintLabel.textColor = NSColor.white.withAlphaComponent(0.18)
        panicHintLabel.alignment = .center
        panicHintLabel.translatesAutoresizingMaskIntoConstraints = false

        let centerStack = NSStackView(views: [ringView, instructionLabel])
        centerStack.orientation = .vertical
        centerStack.alignment = .centerX
        centerStack.spacing = 16
        centerStack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(centerStack)
        addSubview(panicHintLabel)

        NSLayoutConstraint.activate([
            centerStack.centerXAnchor.constraint(equalTo: centerXAnchor),
            centerStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            panicHintLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            panicHintLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -28),
        ])
    }

    func update(progress: Double) {
        ringView.progress = progress
        let isHolding = progress > 0.001
        instructionLabel.textColor = NSColor.white.withAlphaComponent(isHolding ? 0.94 : 0.55)
        instructionLabel.stringValue = isHolding ? "Keep holding…" : "Hold Esc"
    }
}

private final class BrandUnlockGaugeView: NSView {
    var progress: Double = 0 {
        didSet {
            if abs(progress - oldValue) > 0.002 {
                needsDisplay = true
            }
        }
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let box = bounds.insetBy(dx: 4, dy: 4)
        LittyTheme.drawBrandMark(
            in: ctx,
            rect: box,
            color: NSColor.white.withAlphaComponent(0.94).cgColor,
            progress: progress
        )
    }
}
