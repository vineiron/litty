import AppKit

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
    private let ringView = BrandUnlockProgressView()
    private let titleLabel = NSTextField(labelWithString: "Clean Mode")
    private let statusLabel = NSTextField(labelWithString: "Keyboard & trackpad locked")
    private let instructionLabel = NSTextField(labelWithString: "Hold Esc for 2.5s to unlock")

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
            ringView.widthAnchor.constraint(equalToConstant: 96),
            ringView.heightAnchor.constraint(equalToConstant: 96),
        ])

        titleLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.62)
        titleLabel.alignment = .center

        statusLabel.font = .systemFont(ofSize: 12, weight: .regular)
        statusLabel.textColor = NSColor.white.withAlphaComponent(0.32)
        statusLabel.alignment = .center

        instructionLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        instructionLabel.textColor = NSColor.white.withAlphaComponent(0.46)
        instructionLabel.alignment = .center

        let titleGroup = NSStackView(views: [titleLabel, statusLabel])
        titleGroup.orientation = .vertical
        titleGroup.alignment = .centerX
        titleGroup.spacing = 4

        let centerStack = NSStackView(views: [ringView, titleGroup, instructionLabel])
        centerStack.orientation = .vertical
        centerStack.alignment = .centerX
        centerStack.spacing = 18
        centerStack.setCustomSpacing(16, after: ringView)
        centerStack.setCustomSpacing(20, after: titleGroup)
        centerStack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(centerStack)

        NSLayoutConstraint.activate([
            centerStack.centerXAnchor.constraint(equalTo: centerXAnchor),
            centerStack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    func update(progress: Double) {
        ringView.progress = progress
        let isHolding = progress > 0.001
        titleLabel.textColor = NSColor.white.withAlphaComponent(isHolding ? 0.90 : 0.62)
        instructionLabel.textColor = NSColor.white.withAlphaComponent(isHolding ? 0.95 : 0.46)
        instructionLabel.stringValue = isHolding ? "Unlocking…" : "Hold Esc for 2.5s to unlock"
    }
}

private final class BrandUnlockProgressView: NSView {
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

        if progress > 0.002 {
            ctx.saveGState()
            let colors = [
                NSColor.white.withAlphaComponent(CGFloat(progress) * 0.22).cgColor,
                NSColor.white.withAlphaComponent(0).cgColor,
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                let center = CGPoint(x: bounds.midX, y: bounds.midY)
                ctx.drawRadialGradient(
                    gradient,
                    startCenter: center,
                    startRadius: 0,
                    endCenter: center,
                    endRadius: min(bounds.width, bounds.height) * 0.5,
                    options: .drawsBeforeStartLocation
                )
            }
            ctx.restoreGState()
        }

        let box = bounds.insetBy(dx: 16, dy: 16)
        LittyTheme.drawBrandMark(
            in: ctx,
            rect: box,
            color: NSColor.white.withAlphaComponent(0.94).cgColor,
            progress: progress
        )
    }
}
