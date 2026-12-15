import AppKit

/// Pure-black borderless overlay covering a single display above normal apps & menu bar.
/// Makes screen dust and smudges immediately visible while showing a restrained, centered I-1 unlock ring.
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

/// Pure AppKit / CoreGraphics HUD drawn centered on the pure-black overlay using Litty's I-1 gauge mark.
private final class CleanModeHUDView: NSView {
    private let ringView = BrandUnlockGaugeView()
    private let titleLabel = NSTextField(labelWithString: "Clean Mode")
    private let instructionLabel = NSTextField(labelWithString: "Hold Esc for 2.5s to unlock")
    private let countdownLabel = NSTextField(labelWithString: "")
    private let caveatLabel = NSTextField(labelWithString: "⌘⌥⌃ Esc instant exit · Avoid Touch ID / Power")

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

        titleLabel.attributedStringValue = LittyTheme.attributed(
            "Clean Mode",
            font: .systemFont(ofSize: 17, weight: .semibold),
            color: NSColor.white.withAlphaComponent(0.45),
            tracking: -0.25
        )
        titleLabel.alignment = .center

        instructionLabel.font = .monospacedSystemFont(ofSize: 12.5, weight: .medium)
        instructionLabel.textColor = NSColor.white.withAlphaComponent(0.55)
        instructionLabel.alignment = .center

        countdownLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        countdownLabel.textColor = NSColor.white.withAlphaComponent(0.28)
        countdownLabel.alignment = .center

        caveatLabel.font = .systemFont(ofSize: 10.5, weight: .regular)
        caveatLabel.textColor = NSColor.white.withAlphaComponent(0.22)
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
        stack.spacing = 7
        stack.setCustomSpacing(16, after: ringView)
        stack.setCustomSpacing(16, after: instructionLabel)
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
        titleLabel.attributedStringValue = LittyTheme.attributed(
            "Clean Mode",
            font: .systemFont(ofSize: 17, weight: .semibold),
            color: NSColor.white.withAlphaComponent(isHolding ? 0.92 : 0.45),
            tracking: -0.25
        )
        instructionLabel.textColor = NSColor.white.withAlphaComponent(isHolding ? 0.95 : 0.55)
        instructionLabel.stringValue = isHolding
            ? "Keep holding Esc…"
            : "Hold Esc for 2.5s to unlock"

        let mins = max(0, remainingSeconds) / 60
        let secs = max(0, remainingSeconds) % 60
        countdownLabel.stringValue = String(format: "Auto-unlock in %d:%02d", mins, secs)
    }
}

/// Renders Litty's canonical I-1 ("Sharp Classic" Gauge Arc) as a live hold-to-unlock progress gauge.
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
