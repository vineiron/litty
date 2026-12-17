import AppKit
import QuartzCore

enum LittyAccent: Equatable {
    case nominal
    case caution
    case control
    case danger

    func color(dark: Bool) -> NSColor {
        switch self {
        case .nominal:
            dark
                ? NSColor(red: 0.188, green: 0.820, blue: 0.345, alpha: 1)
                : NSColor(red: 0.141, green: 0.541, blue: 0.239, alpha: 1)
        case .caution:
            dark
                ? NSColor(red: 1.0, green: 0.624, blue: 0.039, alpha: 1)
                : NSColor(red: 0.720, green: 0.370, blue: 0.0, alpha: 1)
        case .control:
            dark
                ? NSColor(red: 0.039, green: 0.518, blue: 1.0, alpha: 1)
                : NSColor(red: 0.0, green: 0.478, blue: 1.0, alpha: 1)
        case .danger:
            dark
                ? NSColor(red: 1.0, green: 0.271, blue: 0.227, alpha: 1)
                : NSColor(red: 0.843, green: 0.0, blue: 0.082, alpha: 1)
        }
    }
}

enum LittyTheme {
    static let popoverWidth: CGFloat = 328
    static let outerPadding: CGFloat = 18
    static let cardRadius: CGFloat = 10
    static let buttonRadius: CGFloat = 9
    static let pillRadius: CGFloat = 6

    static let easeOutCurve = CAMediaTimingFunction(controlPoints: 0.23, 1.0, 0.32, 1.0)
    static let pressDuration: CFTimeInterval = 0.11
    static let hoverDuration: CFTimeInterval = 0.12
    static let stateDuration: CFTimeInterval = 0.16

    static var shouldReduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    static var shouldReduceTransparency: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }

    static var shouldIncreaseContrast: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    static func isDark(_ appearance: NSAppearance?) -> Bool {
        let match = (appearance ?? NSApp.effectiveAppearance).bestMatch(from: [.darkAqua, .aqua])
        return match == .darkAqua
    }

    static func surfaceElevated(dark: Bool) -> NSColor {
        if shouldReduceTransparency {
            return dark ? NSColor(white: 0.17, alpha: 1.0) : NSColor(white: 0.93, alpha: 1.0)
        }
        return dark ? NSColor(white: 1.0, alpha: 0.055) : NSColor(white: 0.0, alpha: 0.042)
    }

    static func surfaceHover(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.10) : NSColor(white: 0.0, alpha: 0.075)
    }

    static func surfacePressed(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.145) : NSColor(white: 0.0, alpha: 0.11)
    }

    static func surfaceControl(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.075) : NSColor(white: 1.0, alpha: 0.86)
    }

    static func surfaceControlHover(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.13) : NSColor(white: 1.0, alpha: 0.98)
    }

    static func trackFill(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.12) : NSColor(white: 0.0, alpha: 0.09)
    }

    static func monochromeActiveFill(dark: Bool) -> NSColor {
        dark ? NSColor.white : NSColor(white: 0.08, alpha: 1.0)
    }

    static func monochromeActiveInk(dark: Bool) -> NSColor {
        dark ? NSColor(white: 0.05, alpha: 1.0) : NSColor.white
    }

    static func hairline(dark: Bool) -> NSColor {
        let boost: CGFloat = shouldIncreaseContrast ? 0.09 : 0.0
        return dark
            ? NSColor(white: 1.0, alpha: 0.085 + boost)
            : NSColor(white: 0.0, alpha: 0.08 + boost)
    }

    static func hairlineStrong(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.17) : NSColor(white: 0.0, alpha: 0.15)
    }

    static let heroMetricFont = NSFont.monospacedDigitSystemFont(ofSize: 26, weight: .light)
    static let blockTitleFont = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
    static let rowTitleMediumFont = NSFont.systemFont(ofSize: 12.5, weight: .medium)
    static let rowTitleFont = NSFont.systemFont(ofSize: 12.5, weight: .regular)
    static let rowSubFont = NSFont.systemFont(ofSize: 11, weight: .medium)
    static let monoValueFont = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
    static let shortcutFont = NSFont.systemFont(ofSize: 11.5, weight: .regular)
    static let compactShortcutFont = NSFont.systemFont(ofSize: 10.5, weight: .regular)

    static func performHaptic(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }

    static func drawBrandMark(
        in ctx: CGContext,
        rect: CGRect,
        color: CGColor,
        progress: Double? = nil
    ) {
        ctx.saveGState()
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let center = CGPoint(x: rect.midX, y: rect.midY)
        let dim = min(rect.width, rect.height)
        let radius = dim * 0.375
        let strokeW = dim * 0.165

        let startA: CGFloat = 0.14
        let endA: CGFloat = -.pi / 2.0 - 0.14

        if let progress {
            let track = CGMutablePath()
            track.addArc(center: center, radius: radius, startAngle: startA, endAngle: endA, clockwise: false)
            ctx.addPath(track)
            ctx.setStrokeColor(color.copy(alpha: 0.22) ?? color)
            ctx.setLineWidth(strokeW)
            ctx.setLineCap(.butt)
            ctx.strokePath()

            let clamped = min(max(progress, 0), 1)
            if clamped > 0.002 {
                let totalSpan = (2.0 * .pi) - (startA - endA)
                let sweepEnd = startA + CGFloat(clamped) * totalSpan
                let active = CGMutablePath()
                active.addArc(center: center, radius: radius, startAngle: startA, endAngle: sweepEnd, clockwise: false)
                ctx.addPath(active)
                ctx.setStrokeColor(color)
                ctx.setLineWidth(strokeW)
                ctx.setLineCap(.butt)
                ctx.strokePath()
            }
        } else {
            let arc = CGMutablePath()
            arc.addArc(center: center, radius: radius, startAngle: startA, endAngle: endA, clockwise: false)
            ctx.addPath(arc)
            ctx.setStrokeColor(color)
            ctx.setLineWidth(strokeW)
            ctx.setLineCap(.butt)
            ctx.strokePath()
        }

        let dotD = dim * 0.215
        let dotX = center.x + radius * cos(-.pi / 4.0) - dotD / 2.0
        let dotY = center.y + radius * sin(-.pi / 4.0) - dotD / 2.0
        let dotAlpha: CGFloat = progress.map { $0 > 0.002 ? 0.96 : 0.45 } ?? 1.0
        ctx.setFillColor(color.copy(alpha: dotAlpha) ?? color)
        ctx.fillEllipse(in: CGRect(x: dotX, y: dotY, width: dotD, height: dotD))
        ctx.restoreGState()
    }

    static func makeBrandTemplateImage(pointSize: CGFloat, accessibilityDescription: String) -> NSImage {
        let size = NSSize(width: pointSize, height: pointSize)
        let image = NSImage(size: size, flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let box = rect.insetBy(dx: pointSize * 0.07, dy: pointSize * 0.07)
            drawBrandMark(in: ctx, rect: box, color: NSColor.labelColor.cgColor)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = accessibilityDescription
        return image
    }

    static func makeBrandTintedImage(pointSize: CGFloat, color: NSColor, accessibilityDescription: String) -> NSImage {
        let size = NSSize(width: pointSize, height: pointSize)
        let image = NSImage(size: size, flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let box = rect.insetBy(dx: pointSize * 0.07, dy: pointSize * 0.07)
            drawBrandMark(in: ctx, rect: box, color: color.cgColor)
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = accessibilityDescription
        return image
    }
}

final class LittySwitch: NSView {
    var onToggle: ((Bool) -> Void)?

    var isOn: Bool = false {
        didSet {
            if isOn != oldValue {
                updateAppearance(animated: true)
            }
        }
    }

    var isEnabled: Bool = true {
        didSet {
            if isEnabled != oldValue {
                alphaValue = isEnabled ? 1.0 : 0.42
                updateAppearance(animated: false)
            }
        }
    }

    private let trackLayer = CALayer()
    private let knobLayer = CALayer()
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false

    override init(frame frameRect: NSRect) {
        super.init(frame: NSRect(x: 0, y: 0, width: 28, height: 16))
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false

        trackLayer.frame = CGRect(x: 0, y: 0, width: 28, height: 16)
        trackLayer.cornerRadius = 8
        trackLayer.cornerCurve = .continuous

        knobLayer.frame = CGRect(x: 2, y: 2, width: 12, height: 12)
        knobLayer.cornerRadius = 6
        knobLayer.shadowColor = NSColor.black.cgColor
        knobLayer.shadowOpacity = 0.22
        knobLayer.shadowRadius = 1.5
        knobLayer.shadowOffset = CGSize(width: 0, height: -0.5)

        layer?.addSublayer(trackLayer)
        layer?.addSublayer(knobLayer)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 28),
            heightAnchor.constraint(equalToConstant: 16),
        ])
        updateAppearance(animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func setOn(_ on: Bool, animated: Bool) {
        let changed = (on != isOn)
        isOn = on
        if !changed {
            updateAppearance(animated: false)
        } else if !animated {
            updateAppearance(animated: false)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            isHovered = false
            updateAppearance(animated: false)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance(animated: false)
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateAppearance(animated: false)
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateAppearance(animated: false)
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
    }

    override func mouseUp(with event: NSEvent) {
        guard isEnabled else { return }
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        guard inside else { return }
        isOn.toggle()
        LittyTheme.performHaptic(.generic)
        onToggle?(isOn)
    }

    private func updateAppearance(animated: Bool) {
        let dark = LittyTheme.isDark(effectiveAppearance)
        let targetX: CGFloat = isOn ? 14 : 2
        let bgColor: CGColor
        let knobColor: CGColor

        if isOn {
            bgColor = LittyTheme.monochromeActiveFill(dark: dark).cgColor
            knobColor = LittyTheme.monochromeActiveInk(dark: dark).cgColor
        } else {
            bgColor = (isHovered ? LittyTheme.surfaceHover(dark: dark) : LittyTheme.trackFill(dark: dark)).cgColor
            knobColor = (dark ? NSColor(white: 0.78, alpha: 1) : NSColor.white).cgColor
        }

        CATransaction.begin()
        if animated && !LittyTheme.shouldReduceMotion {
            CATransaction.setAnimationDuration(LittyTheme.stateDuration)
            CATransaction.setAnimationTimingFunction(LittyTheme.easeOutCurve)
        } else {
            CATransaction.setDisableActions(true)
        }
        trackLayer.backgroundColor = bgColor
        knobLayer.backgroundColor = knobColor
        knobLayer.frame = CGRect(x: targetX, y: 2, width: 12, height: 12)
        CATransaction.commit()
    }
}

final class LittyHairlineSlider: NSView {
    enum Mode {
        case batteryCap
        case fanSpeed
    }

    private let mode: Mode
    var onPreviewValue: ((Double) -> Void)?
    var onCommitValue: ((Double) -> Void)?

    private var fillFraction: CGFloat = 0
    private var thumbFraction: CGFloat = 0.8
    private var isActive: Bool = false
    private var isInteractive: Bool = false
    private(set) var isDragging: Bool = false
    private var isHovered: Bool = false
    private var lastSnappedStep: Int?
    private var trackingArea: NSTrackingArea?

    init(mode: Mode) {
        self.mode = mode
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 16).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isOpaque: Bool { false }

    func update(fillFraction: CGFloat, thumbFraction: CGFloat, isActive: Bool, interactive: Bool) {
        self.isInteractive = interactive
        guard !isDragging else { return }
        let clampedFill = min(max(fillFraction, 0), 1)
        let clampedThumb = min(max(thumbFraction, 0), 1)
        if abs(clampedFill - self.fillFraction) > 0.002
            || abs(clampedThumb - self.thumbFraction) > 0.002
            || self.isActive != isActive
        {
            self.fillFraction = clampedFill
            self.thumbFraction = clampedThumb
            self.isActive = isActive
            needsDisplay = true
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            isHovered = false
            isDragging = false
            lastSnappedStep = nil
            needsDisplay = true
        }
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        if isInteractive { NSCursor.resizeLeftRight.set() }
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        if !isDragging { NSCursor.arrow.set() }
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        guard isInteractive else { return }
        isDragging = true
        isActive = true
        lastSnappedStep = nil
        updateDrag(from: event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging else { return }
        updateDrag(from: event)
    }

    override func mouseUp(with event: NSEvent) {
        guard isDragging else { return }
        updateDrag(from: event)
        isDragging = false
        lastSnappedStep = nil
        if !isHovered { NSCursor.arrow.set() }
        needsDisplay = true
        let finalValue: Double = switch mode {
        case .batteryCap:
            Double(Int((thumbFraction * 100.0).rounded()))
        case .fanSpeed:
            Double((thumbFraction * 100.0).rounded())
        }
        onCommitValue?(finalValue)
    }

    private func updateDrag(from event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        let pad: CGFloat = 5.5
        let usable = max(1.0, bounds.width - pad * 2)
        let rawFrac = min(max((loc.x - pad) / usable, 0), 1)

        switch mode {
        case .batteryCap:
            let rawPct = Double(rawFrac) * 100.0
            let snapped = min(max(Int((rawPct / 5.0).rounded()) * 5, 60), 90)
            if lastSnappedStep != snapped {
                if lastSnappedStep != nil {
                    LittyTheme.performHaptic(.alignment)
                }
                lastSnappedStep = snapped
            }
            thumbFraction = CGFloat(snapped) / 100.0
            isActive = true
            needsDisplay = true
            onPreviewValue?(Double(snapped))

        case .fanSpeed:
            let pct = Int((Double(rawFrac) * 100.0).rounded())
            if (pct == 0 || pct == 100) && lastSnappedStep != pct {
                LittyTheme.performHaptic(.alignment)
                lastSnappedStep = pct
            } else if pct > 0 && pct < 100 {
                lastSnappedStep = nil
            }
            thumbFraction = CGFloat(pct) / 100.0
            fillFraction = thumbFraction
            isActive = true
            needsDisplay = true
            onPreviewValue?(Double(pct))
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let dark = LittyTheme.isDark(effectiveAppearance)

        let pad: CGFloat = 5.5
        let trackH: CGFloat = 3.5
        let trackW = max(1, bounds.width - pad * 2)
        let trackRect = CGRect(x: pad, y: (bounds.height - trackH) / 2, width: trackW, height: trackH)
        let radius = trackH / 2

        ctx.addPath(CGPath(roundedRect: trackRect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.setFillColor(LittyTheme.trackFill(dark: dark).cgColor)
        ctx.fillPath()

        if fillFraction > 0.005 {
            let fillW = max(trackH, trackW * fillFraction)
            let fillRect = CGRect(x: trackRect.minX, y: trackRect.minY, width: fillW, height: trackH)
            let fillColor: NSColor
            if mode == .batteryCap && fillFraction <= 0.20 && !isActive {
                fillColor = LittyAccent.caution.color(dark: dark)
            } else {
                fillColor = LittyTheme.monochromeActiveFill(dark: dark).withAlphaComponent(isActive ? 0.92 : 0.58)
            }
            ctx.addPath(CGPath(roundedRect: fillRect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.setFillColor(fillColor.cgColor)
            ctx.fillPath()
        }

        if isInteractive || isActive {
            let knobD: CGFloat = (isDragging || isHovered) ? 12.0 : 10.5
            let cx = trackRect.minX + trackW * thumbFraction
            let knobRect = CGRect(x: cx - knobD / 2, y: (bounds.height - knobD) / 2, width: knobD, height: knobD)
            let knobAlpha: CGFloat = isActive ? 1.0 : (isHovered ? 0.78 : 0.42)
            let knobColor = LittyTheme.monochromeActiveFill(dark: dark).withAlphaComponent(knobAlpha)

            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -0.5), blur: 2.5, color: NSColor.black.withAlphaComponent(0.35).cgColor)
            ctx.setFillColor(knobColor.cgColor)
            ctx.fillEllipse(in: knobRect)
            ctx.restoreGState()
        }
    }
}

final class LittyModeSegmentControl: NSView {
    enum Selection: Equatable {
        case first
        case second
    }

    private let onSelect: (Selection) -> Void
    private let firstButton: MiniModeSegmentButton
    private let secondButton: MiniModeSegmentButton

    var selection: Selection? {
        didSet {
            if selection != oldValue {
                firstButton.isSelectedSegment = (selection == .first)
                secondButton.isSelectedSegment = (selection == .second)
            }
        }
    }

    init(firstTitle: String, secondTitle: String, onSelect: @escaping (Selection) -> Void) {
        self.onSelect = onSelect
        self.firstButton = MiniModeSegmentButton(title: firstTitle)
        self.secondButton = MiniModeSegmentButton(title: secondTitle)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.75
        translatesAutoresizingMaskIntoConstraints = false

        firstButton.onClick = { [weak self] in
            guard let self else { return }
            LittyTheme.performHaptic(.generic)
            self.onSelect(.first)
        }
        secondButton.onClick = { [weak self] in
            guard let self else { return }
            LittyTheme.performHaptic(.generic)
            self.onSelect(.second)
        }

        let stack = NSStackView(views: [firstButton, secondButton])
        stack.orientation = .horizontal
        stack.distribution = .fillEqually
        stack.spacing = 1.5
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 20),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
        ])
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    private func updateColors() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = LittyTheme.surfaceElevated(dark: dark).cgColor
            layer?.borderColor = LittyTheme.hairline(dark: dark).cgColor
        }
    }
}

private final class MiniModeSegmentButton: NSView {
    var onClick: (() -> Void)?
    private let label = NSTextField(labelWithString: "")
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var isPressed: Bool = false

    var isSelectedSegment: Bool = false {
        didSet {
            if isSelectedSegment != oldValue { updateColors() }
        }
    }

    init(title: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 4.25
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        label.stringValue = title
        label.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        label.alignment = .center
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            isHovered = false
            isPressed = false
            updateColors()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateColors()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        isPressed = false
        updateColors()
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        updateColors()
    }

    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        isPressed = false
        updateColors()
        if inside { onClick?() }
    }

    private func updateColors() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if isSelectedSegment {
                layer?.backgroundColor = (dark ? NSColor(white: 1.0, alpha: 0.165) : NSColor.white).cgColor
                layer?.shadowColor = NSColor.black.cgColor
                layer?.shadowOpacity = dark ? 0.18 : 0.12
                layer?.shadowRadius = 1.2
                layer?.shadowOffset = CGSize(width: 0, height: -0.5)
                label.font = NSFont.systemFont(ofSize: 10, weight: .semibold)
                label.textColor = .labelColor
            } else {
                layer?.shadowOpacity = 0
                label.font = NSFont.systemFont(ofSize: 10, weight: .medium)
                if isPressed {
                    layer?.backgroundColor = LittyTheme.surfacePressed(dark: dark).cgColor
                    label.textColor = .labelColor
                } else if isHovered {
                    layer?.backgroundColor = LittyTheme.surfaceHover(dark: dark).cgColor
                    label.textColor = .secondaryLabelColor
                } else {
                    layer?.backgroundColor = NSColor.clear.cgColor
                    label.textColor = .tertiaryLabelColor
                }
            }
        }
    }
}

final class LittyCaptureTileButton: NSView {
    private let onClick: () -> Void
    private let titleLabel = NSTextField(labelWithString: "")
    private let shortcutLabel = NSTextField(labelWithString: "")
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var isPressed: Bool = false

    init(title: String, shortcut: String, onClick: @escaping () -> Void) {
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = LittyTheme.buttonRadius
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.stringValue = title
        titleLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        titleLabel.textColor = .labelColor
        titleLabel.alignment = .center

        shortcutLabel.stringValue = shortcut
        shortcutLabel.font = LittyTheme.compactShortcutFont
        shortcutLabel.textColor = .tertiaryLabelColor
        shortcutLabel.alignment = .center

        let stack = NSStackView(views: [titleLabel, shortcutLabel])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 44),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func setShortcutDimmed(_ dimmed: Bool) {
        shortcutLabel.alphaValue = dimmed ? 0.30 : 1.0
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            isHovered = false
            isPressed = false
            layer?.removeAnimation(forKey: "littyTilePress")
            layer?.transform = CATransform3DIdentity
            updateColors()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateColors()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        if isPressed {
            isPressed = false
            animatePress(pressed: false)
        }
        updateColors()
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        updateColors()
        animatePress(pressed: true)
    }

    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        isPressed = false
        updateColors()
        animatePress(pressed: false)
        if inside { onClick() }
    }

    private func animatePress(pressed: Bool) {
        guard !LittyTheme.shouldReduceMotion, let layer else { return }
        let target: CGFloat = pressed ? 0.968 : 1.0
        let cx = bounds.midX
        let cy = bounds.midY
        var t = CATransform3DIdentity
        t = CATransform3DTranslate(t, cx, cy, 0)
        t = CATransform3DScale(t, target, target, 1.0)
        t = CATransform3DTranslate(t, -cx, -cy, 0)
        let anim = CABasicAnimation(keyPath: "transform")
        anim.fromValue = layer.presentation()?.transform ?? layer.transform
        anim.toValue = t
        anim.duration = LittyTheme.pressDuration
        anim.timingFunction = LittyTheme.easeOutCurve
        layer.transform = t
        layer.add(anim, forKey: "littyTilePress")
    }

    private func updateColors() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if isPressed {
                layer?.backgroundColor = LittyTheme.surfacePressed(dark: dark).cgColor
            } else if isHovered {
                layer?.backgroundColor = LittyTheme.surfaceHover(dark: dark).cgColor
            } else {
                layer?.backgroundColor = LittyTheme.surfaceElevated(dark: dark).cgColor
            }
        }
    }
}

final class LittyDurationPillButton: NSView {
    struct Option {
        let title: String
        let value: Int
    }

    private let options: [Option]
    private let onSelect: (Int) -> Void
    private var selectedValue: Int
    private var customTint: LittyAccent?

    private let titleLabel = NSTextField(labelWithString: "")
    private let chevronView = NSImageView()
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false

    init(options: [Option], initialValue: Int, onSelect: @escaping (Int) -> Void) {
        self.options = options
        self.selectedValue = initialValue
        self.onSelect = onSelect
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = LittyTheme.pillRadius
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        titleLabel.textColor = .secondaryLabelColor

        let cfg = NSImage.SymbolConfiguration(pointSize: 8.5, weight: .semibold)
        chevronView.image = NSImage(systemSymbolName: "chevron.up.chevron.down", accessibilityDescription: "Choose duration")?
            .withSymbolConfiguration(cfg)
        chevronView.contentTintColor = .tertiaryLabelColor
        chevronView.translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView(views: [titleLabel, chevronView])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 3
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 21),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        select(value: initialValue)
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func select(value: Int) {
        selectedValue = value
        if let match = options.first(where: { $0.value == value }) {
            titleLabel.stringValue = match.title
        }
    }

    func setDisplay(text: String, selectedValue: Int, accent: LittyAccent?) {
        self.selectedValue = selectedValue
        self.titleLabel.stringValue = text
        self.customTint = accent
        updateColors()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            isHovered = false
            updateColors()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateColors()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateColors()
    }

    override func mouseDown(with event: NSEvent) {
        let menu = NSMenu()
        for option in options {
            let item = NSMenuItem(title: option.title, action: #selector(menuItemPicked(_:)), keyEquivalent: "")
            item.target = self
            item.tag = option.value
            item.state = (option.value == selectedValue) ? .on : .off
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -4), in: self)
    }

    @objc private func menuItemPicked(_ sender: NSMenuItem) {
        select(value: sender.tag)
        onSelect(sender.tag)
    }

    private func updateColors() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = isHovered ? LittyTheme.surfaceHover(dark: dark).cgColor : NSColor.clear.cgColor
            if let accent = customTint {
                let c = accent.color(dark: dark)
                titleLabel.textColor = c
                chevronView.contentTintColor = c.withAlphaComponent(0.75)
            } else {
                titleLabel.textColor = isHovered ? .labelColor : .secondaryLabelColor
                chevronView.contentTintColor = isHovered ? .secondaryLabelColor : .tertiaryLabelColor
            }
        }
    }
}

final class LittyInfoButton: NSView {
    private let iconView = NSImageView()
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var customTint: LittyAccent?

    init(tooltip: String, accent: LittyAccent? = nil) {
        self.customTint = accent
        super.init(frame: NSRect(x: 0, y: 0, width: 14, height: 14))
        translatesAutoresizingMaskIntoConstraints = false
        self.toolTip = tooltip

        let cfg = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .regular)
        iconView.image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: "Info")?
            .withSymbolConfiguration(cfg)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 14),
            heightAnchor.constraint(equalToConstant: 14),
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        updateTint()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func update(tooltip: String, accent: LittyAccent? = nil) {
        self.toolTip = tooltip
        self.customTint = accent
        updateTint()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            isHovered = false
            updateTint()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateTint()
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateTint()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateTint()
    }

    private func updateTint() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        if let accent = customTint {
            iconView.contentTintColor = accent.color(dark: dark)
        } else {
            iconView.contentTintColor = isHovered ? .labelColor : .tertiaryLabelColor
        }
    }
}

final class LittyGhostActionRow: NSView {
    private let onClick: () -> Void
    private let titleLabel = NSTextField(labelWithString: "")
    private let trailingLabel = NSTextField(labelWithString: "")
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var isPressed: Bool = false

    init(title: String, trailing: String, onClick: @escaping () -> Void) {
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.stringValue = title
        titleLabel.font = LittyTheme.rowTitleMediumFont
        titleLabel.textColor = .labelColor

        trailingLabel.stringValue = trailing
        trailingLabel.font = LittyTheme.shortcutFont
        trailingLabel.textColor = .tertiaryLabelColor
        trailingLabel.alignment = .right

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [titleLabel, spacer, trailingLabel])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 28),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            isHovered = false
            isPressed = false
            updateColors()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateColors()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        isPressed = false
        updateColors()
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        updateColors()
    }

    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        isPressed = false
        updateColors()
        if inside { onClick() }
    }

    private func updateColors() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if isPressed {
                layer?.backgroundColor = LittyTheme.surfacePressed(dark: dark).cgColor
            } else if isHovered {
                layer?.backgroundColor = LittyTheme.surfaceElevated(dark: dark).cgColor
            } else {
                layer?.backgroundColor = NSColor.clear.cgColor
            }
            trailingLabel.textColor = isHovered ? .secondaryLabelColor : .tertiaryLabelColor
        }
    }
}

final class LittySegmentedTabs: NSView {
    private let onSelect: (Int) -> Void
    private var buttons: [SegmentTabButton] = []
    private(set) var selectedIndex: Int = 0

    init(titles: [String], onSelect: @escaping (Int) -> Void) {
        self.onSelect = onSelect
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.75
        translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.distribution = .fillEqually
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        for (idx, title) in titles.enumerated() {
            let btn = SegmentTabButton(title: title) { [weak self] in
                self?.select(index: idx, notify: true)
            }
            buttons.append(btn)
            stack.addArrangedSubview(btn)
        }

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 28),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
        ])

        select(index: 0, notify: false)
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func select(index: Int, notify: Bool) {
        guard buttons.indices.contains(index) else { return }
        selectedIndex = index
        for (i, b) in buttons.enumerated() {
            b.isSelectedTab = (i == index)
        }
        if notify { onSelect(index) }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    private func updateColors() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = LittyTheme.surfaceElevated(dark: dark).cgColor
            layer?.borderColor = LittyTheme.hairline(dark: dark).cgColor
        }
    }
}

private final class SegmentTabButton: NSView {
    private let onClick: () -> Void
    private let label = NSTextField(labelWithString: "")
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false

    var isSelectedTab: Bool = false {
        didSet { updateColors() }
    }

    init(title: String, onClick: @escaping () -> Void) {
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        label.stringValue = title
        label.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateColors()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateColors()
    }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onClick()
        }
    }

    private func updateColors() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if isSelectedTab {
                layer?.backgroundColor = LittyTheme.surfaceControlHover(dark: dark).cgColor
                label.textColor = .labelColor
            } else {
                layer?.backgroundColor = NSColor.clear.cgColor
                label.textColor = isHovered ? .labelColor : .secondaryLabelColor
            }
        }
    }
}

final class LittyCardView: NSView {
    var statusAccent: LittyAccent? {
        didSet {
            if statusAccent != oldValue { updateAppearanceColors() }
        }
    }

    init(cornerRadius: CGFloat = LittyTheme.cardRadius) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.75
        updateAppearanceColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearanceColors()
    }

    private func updateAppearanceColors() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if let accent = statusAccent {
                let c = accent.color(dark: dark)
                layer?.backgroundColor = c.withAlphaComponent(dark ? 0.12 : 0.09).cgColor
                layer?.borderColor = c.withAlphaComponent(dark ? 0.30 : 0.25).cgColor
            } else {
                layer?.backgroundColor = LittyTheme.surfaceElevated(dark: dark).cgColor
                layer?.borderColor = LittyTheme.hairline(dark: dark).cgColor
            }
        }
    }
}

final class LittyTactileButton: NSView {
    enum Style {
        case compactPill(title: String)
        case plainText(title: String, accent: LittyAccent? = nil)
    }

    private let style: Style
    private let onClick: () -> Void
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var isPressed: Bool = false
    private let titleLabel = NSTextField(labelWithString: "")

    var isEnabled: Bool = true {
        didSet {
            if !isEnabled {
                isHovered = false
                isPressed = false
                layer?.removeAnimation(forKey: "littyPress")
                layer?.transform = CATransform3DIdentity
            }
            alphaValue = isEnabled ? 1.0 : 0.55
            updateColors()
        }
    }

    var titleText: String = "" {
        didSet { titleLabel.stringValue = titleText }
    }

    init(style: Style, onClick: @escaping () -> Void) {
        self.style = style
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.75
        translatesAutoresizingMaskIntoConstraints = false
        setupContent()
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    private func setupContent() {
        switch style {
        case let .compactPill(title):
            layer?.cornerRadius = LittyTheme.pillRadius
            titleText = title
            titleLabel.stringValue = title
            titleLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
            titleLabel.textColor = .labelColor
            titleLabel.alignment = .center
            titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
            titleLabel.setContentHuggingPriority(.required, for: .horizontal)
            titleLabel.translatesAutoresizingMaskIntoConstraints = false
            addSubview(titleLabel)
            setContentCompressionResistancePriority(.required, for: .horizontal)
            setContentHuggingPriority(.required, for: .horizontal)
            NSLayoutConstraint.activate([
                heightAnchor.constraint(equalToConstant: 21),
                titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
                titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9),
                titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])

        case let .plainText(title, accent):
            layer?.cornerRadius = 5
            layer?.borderWidth = 0
            titleText = title
            titleLabel.stringValue = title
            titleLabel.font = NSFont.systemFont(ofSize: 11.5, weight: accent != nil ? .medium : .regular)
            titleLabel.textColor = .tertiaryLabelColor
            titleLabel.translatesAutoresizingMaskIntoConstraints = false
            addSubview(titleLabel)
            NSLayoutConstraint.activate([
                heightAnchor.constraint(equalToConstant: 22),
                titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
                titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
                titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            isHovered = false
            isPressed = false
            layer?.removeAnimation(forKey: "littyPress")
            layer?.transform = CATransform3DIdentity
            updateColors()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    override func mouseEntered(with event: NSEvent) {
        guard isEnabled else { return }
        isHovered = true
        updateColors()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        if isPressed {
            isPressed = false
            animatePress(pressed: false)
        }
        updateColors()
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        isPressed = true
        updateColors()
        animatePress(pressed: true)
    }

    override func mouseUp(with event: NSEvent) {
        guard isEnabled else { return }
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        isPressed = false
        updateColors()
        animatePress(pressed: false)
        if inside { onClick() }
    }

    private func animatePress(pressed: Bool) {
        guard !LittyTheme.shouldReduceMotion, let layer else { return }
        let target: CGFloat = pressed ? 0.965 : 1.0
        let cx = bounds.midX
        let cy = bounds.midY
        var t = CATransform3DIdentity
        t = CATransform3DTranslate(t, cx, cy, 0)
        t = CATransform3DScale(t, target, target, 1.0)
        t = CATransform3DTranslate(t, -cx, -cy, 0)

        let anim = CABasicAnimation(keyPath: "transform")
        anim.fromValue = layer.presentation()?.transform ?? layer.transform
        anim.toValue = t
        anim.duration = LittyTheme.pressDuration
        anim.timingFunction = LittyTheme.easeOutCurve
        layer.transform = t
        layer.add(anim, forKey: "littyPress")
    }

    private func updateColors() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            switch style {
            case .compactPill:
                if isPressed {
                    layer?.backgroundColor = LittyTheme.surfacePressed(dark: dark).cgColor
                } else if isHovered {
                    layer?.backgroundColor = LittyTheme.surfaceControlHover(dark: dark).cgColor
                } else {
                    layer?.backgroundColor = LittyTheme.surfaceControl(dark: dark).cgColor
                }
                layer?.borderColor = (isHovered ? LittyTheme.hairlineStrong(dark: dark) : LittyTheme.hairline(dark: dark)).cgColor

            case let .plainText(_, accent):
                layer?.backgroundColor = (isHovered ? LittyTheme.surfaceHover(dark: dark) : NSColor.clear).cgColor
                if let accent {
                    titleLabel.textColor = accent.color(dark: dark)
                } else {
                    titleLabel.textColor = isHovered ? .labelColor : .tertiaryLabelColor
                }
            }
        }
    }
}

final class LittyHairlineDivider: NSView {
    private let vertical: Bool

    init(vertical: Bool = false) {
        self.vertical = vertical
        super.init(frame: .zero)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        if vertical {
            widthAnchor.constraint(equalToConstant: 1).isActive = true
        } else {
            heightAnchor.constraint(equalToConstant: 1).isActive = true
        }
        updateColor()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColor()
    }

    private func updateColor() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = LittyTheme.hairline(dark: dark).cgColor
        }
    }
}
