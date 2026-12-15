import AppKit

/// Pure-black borderless overlay covering a single display at `.screenSaver` level.
/// Makes screen dust and smudges immediately visible while showing a subtle hold-to-unlock HUD.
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
        // Stay above normal apps and menu bar, while staying below critical macOS system dialogs.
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

    func update(unlockProgress: Double, remainingSeconds: Int) {
        hudView?.update(progress: unlockProgress, remainingSeconds: remainingSeconds)
    }
}

/// Pure AppKit / CoreGraphics HUD drawn centered on the pure-black overlay.
private final class CleanModeHUDView: NSView {
    private let ringView = UnlockProgressRingView()
    private let titleLabel = NSTextField(labelWithString: "Clean Mode")
    private let instructionLabel = NSTextField(labelWithString: "Hold Esc for 2.5s to unlock")
    private let countdownLabel = NSTextField(labelWithString: "")
    private let caveatLabel = NSTextField(labelWithString: "Avoid pressing Touch ID / Power button")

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
            ringView.widthAnchor.constraint(equalToConstant: 64),
            ringView.heightAnchor.constraint(equalToConstant: 64),
        ])

        titleLabel.font = .systemFont(ofSize: 18, weight: .semibold)
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.45)
        titleLabel.alignment = .center

        instructionLabel.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        instructionLabel.textColor = NSColor.white.withAlphaComponent(0.55)
        instructionLabel.alignment = .center

        countdownLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        countdownLabel.textColor = NSColor.white.withAlphaComponent(0.30)
        countdownLabel.alignment = .center

        caveatLabel.font = .systemFont(ofSize: 11, weight: .regular)
        caveatLabel.textColor = NSColor.white.withAlphaComponent(0.24)
        caveatLabel.alignment = .center

        let stack = NSStackView(views: [
            ringView,
            titleLabel,
            instructionLabel,
            countdownLabel,
            caveatLabel,
        ])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 8
        stack.setCustomSpacing(14, after: ringView)
        stack.setCustomSpacing(14, after: instructionLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    func update(progress: Double, remainingSeconds: Int) {
        ringView.progress = progress

        let isHolding = progress > 0.001
        let activeAlpha: CGFloat = isHolding ? 0.90 : 0.48
        titleLabel.textColor = NSColor.white.withAlphaComponent(activeAlpha)
        instructionLabel.textColor = NSColor.white.withAlphaComponent(isHolding ? 0.95 : 0.55)
        instructionLabel.stringValue = isHolding
            ? "Keep holding Esc…"
            : "Hold Esc for 2.5s to unlock"

        let mins = max(0, remainingSeconds) / 60
        let secs = max(0, remainingSeconds) % 60
        countdownLabel.stringValue = String(format: "Auto-unlock in %d:%02d", mins, secs)
    }
}

/// Crisp CoreGraphics circular progress ring for hold-to-unlock feedback.
private final class UnlockProgressRingView: NSView {
    var progress: Double = 0 {
        didSet {
            if abs(progress - oldValue) > 0.002 {
                needsDisplay = true
            }
        }
    }

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        let lineWidth: CGFloat = 3.5
        let inset = lineWidth / 2.0 + 2.0
        let radius = (min(bounds.width, bounds.height) / 2.0) - inset
        let center = CGPoint(x: bounds.midX, y: bounds.midY)

        // Subtle background track
        ctx.setLineWidth(lineWidth)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.16).cgColor)
        ctx.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        ctx.strokePath()

        // Active unlock progress arc (clockwise from 12 o'clock)
        if progress > 0.001 {
            let startAngle = CGFloat.pi / 2.0
            let endAngle = startAngle - CGFloat(min(1.0, progress)) * (.pi * 2.0)
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.92).cgColor)
            ctx.setLineCap(.round)
            ctx.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
            ctx.strokePath()
        }

        // Minimal lock glyph centered inside ring
        let symbolName = progress > 0.001 ? "lock.open.fill" : "sparkles"
        let tintAlpha: CGFloat = progress > 0.001 ? 0.90 : 0.42
        let cfg = NSImage.SymbolConfiguration(pointSize: 18, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [NSColor.white.withAlphaComponent(tintAlpha)]))
        if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg)
        {
            let imgSize = img.size
            let drawRect = NSRect(
                x: center.x - imgSize.width / 2.0,
                y: center.y - imgSize.height / 2.0,
                width: imgSize.width,
                height: imgSize.height
            )
            img.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        }
    }
}
