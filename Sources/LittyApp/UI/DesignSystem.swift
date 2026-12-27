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
    static let popoverWidth: CGFloat = 348
    static let outerPadding: CGFloat = 18
    static let cardRadius: CGFloat = 11
    static let buttonRadius: CGFloat = 10
    static let pillRadius: CGFloat = 6.5

    static let easeOutCurve = CAMediaTimingFunction(controlPoints: 0.23, 1.0, 0.32, 1.0)
    static let pressDuration: CFTimeInterval = 0.11
    static let hoverDuration: CFTimeInterval = 0.13
    static let stateDuration: CFTimeInterval = 0.18
    static let glideDuration: CFTimeInterval = 0.22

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
        return dark ? NSColor(white: 1.0, alpha: 0.058) : NSColor(white: 0.0, alpha: 0.040)
    }

    static func surfaceHover(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.105) : NSColor(white: 0.0, alpha: 0.072)
    }

    static func surfacePressed(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.15) : NSColor(white: 0.0, alpha: 0.11)
    }

    static func surfaceControl(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.08) : NSColor(white: 1.0, alpha: 0.88)
    }

    static func surfaceControlHover(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.14) : NSColor(white: 1.0, alpha: 0.98)
    }

    static func specularTopEdge(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.15) : NSColor(white: 1.0, alpha: 0.90)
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
        dark ? NSColor(white: 1.0, alpha: 0.18) : NSColor(white: 0.0, alpha: 0.15)
    }

    static let heroMetricFont = NSFont.monospacedDigitSystemFont(ofSize: 26, weight: .light)
    static let blockTitleFont = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
    static let rowTitleMediumFont = NSFont.systemFont(ofSize: 12.5, weight: .medium)
    static let rowTitleFont = NSFont.systemFont(ofSize: 12.5, weight: .regular)
    static let rowSubFont = NSFont.systemFont(ofSize: 11, weight: .medium)
    static let monoValueFont = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
    static let shortcutFont = NSFont.systemFont(ofSize: 11.5, weight: .regular)
    static let compactShortcutFont = NSFont.systemFont(ofSize: 10.5, weight: .regular)

    static func makeHeroNumber(
        _ text: String,
        suffix: String? = nil,
        suffixSize: CGFloat = 13.5,
        color: NSColor = .labelColor
    ) -> NSAttributedString {
        let str = NSMutableAttributedString(
            string: text,
            attributes: [
                .font: heroMetricFont,
                .foregroundColor: color,
                .kern: -0.7,
            ]
        )
        if let suffix, !suffix.isEmpty {
            str.append(
                NSAttributedString(
                    string: suffix,
                    attributes: [
                        .font: NSFont.systemFont(ofSize: suffixSize, weight: .regular),
                        .foregroundColor: NSColor.tertiaryLabelColor,
                    ]
                )
            )
        }
        return str
    }

    static func performHaptic(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }

    static func brandMarkPath(in rect: CGRect) -> CGPath {
        let side = min(rect.width, rect.height)
        let origin = CGPoint(x: rect.midX - side / 2.0, y: rect.midY - side / 2.0)
        var arm = side * 0.3604
        var gap = side * 0.1667
        if side < 32 {
            arm = (arm * 2.0).rounded() / 2.0
            gap = (gap * 2.0).rounded() / 2.0
        }
        let corner = side * 0.0952
        let tile = side - arm - gap
        let left = origin.x
        let top = origin.y
        let right = left + side
        let bottom = top + side
        let armEdge = left + arm
        let footEdge = bottom - arm

        let path = CGMutablePath()
        path.move(to: CGPoint(x: left, y: top + corner))
        path.addArc(tangent1End: CGPoint(x: left, y: top), tangent2End: CGPoint(x: armEdge, y: top), radius: corner)
        path.addArc(tangent1End: CGPoint(x: armEdge, y: top), tangent2End: CGPoint(x: armEdge, y: footEdge), radius: corner)
        path.addArc(tangent1End: CGPoint(x: armEdge, y: footEdge), tangent2End: CGPoint(x: right, y: footEdge), radius: corner + gap)
        path.addArc(tangent1End: CGPoint(x: right, y: footEdge), tangent2End: CGPoint(x: right, y: bottom), radius: corner)
        path.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: left, y: bottom), radius: corner)
        path.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: top), radius: corner)
        path.closeSubpath()
        path.addRoundedRect(
            in: CGRect(x: right - tile, y: top, width: tile, height: tile),
            cornerWidth: corner,
            cornerHeight: corner
        )
        return path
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

        let mark = brandMarkPath(in: rect)
        if let progress {
            ctx.addPath(mark)
            ctx.setFillColor(color.copy(alpha: 0.22) ?? color)
            ctx.fillPath()

            let clamped = min(max(progress, 0), 1)
            if clamped > 0.002 {
                let bounds = mark.boundingBoxOfPath
                let height = bounds.height * CGFloat(clamped)
                ctx.clip(to: CGRect(x: bounds.minX, y: bounds.maxY - height, width: bounds.width, height: height))
                ctx.addPath(mark)
                ctx.setFillColor(color)
                ctx.fillPath()
            }
        } else {
            ctx.addPath(mark)
            ctx.setFillColor(color)
            ctx.fillPath()
        }
        ctx.restoreGState()
    }

    private static func brandMarkInset(pointSize: CGFloat) -> CGFloat {
        (pointSize * 0.088 * 2.0).rounded() / 2.0
    }

    static func makeBrandTemplateImage(pointSize: CGFloat, accessibilityDescription: String) -> NSImage {
        let size = NSSize(width: pointSize, height: pointSize)
        let image = NSImage(size: size, flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let inset = brandMarkInset(pointSize: pointSize)
            let box = rect.insetBy(dx: inset, dy: inset)
            drawBrandMark(in: ctx, rect: box, color: NSColor.labelColor.cgColor)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = accessibilityDescription
        return image
    }

    static func makeMenuBarImage(
        tint: NSColor?,
        showsUpdateDot: Bool,
        accessibilityDescription: String
    ) -> NSImage {
        let glyphSize: CGFloat = 17
        let padding = NSSize(width: 3, height: 1)
        let size = NSSize(width: glyphSize + padding.width * 2, height: glyphSize + padding.height * 2)
        let image = NSImage(size: size, flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let glyph = rect.insetBy(dx: padding.width, dy: padding.height)
            let inset = brandMarkInset(pointSize: glyphSize)
            let color = (tint ?? .labelColor).cgColor
            drawBrandMark(in: ctx, rect: glyph.insetBy(dx: inset, dy: inset), color: color)
            if showsUpdateDot {
                ctx.setFillColor(color)
                ctx.fillEllipse(in: CGRect(x: glyph.minX + 16, y: glyph.minY - 0.5, width: 3.5, height: 3.5))
            }
            return true
        }
        image.isTemplate = tint == nil
        image.accessibilityDescription = accessibilityDescription
        return image
    }
}

final class LittyFloatingToast {
    static let shared = LittyFloatingToast()

    private var toastPanel: NSPanel?
    private var hideWorkItem: DispatchWorkItem?

    private init() {}

    func show(
        message: String,
        symbolName: String = "checkmark.circle.fill",
        accent: LittyAccent = .nominal,
        on screen: NSScreen? = nil,
        duration: TimeInterval = 1.6
    ) {
        dismiss()

        let mouse = NSEvent.mouseLocation
        let targetScreen = screen
            ?? NSScreen.screens.first(where: { $0.frame.contains(mouse) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let visible = targetScreen?.visibleFrame else { return }

        let label = NSTextField(labelWithString: message)
        label.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        label.textColor = NSColor.white.withAlphaComponent(0.95)
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.sizeToFit()

        let iconCfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [accent.color(dark: true)]))
        let iconView = NSImageView()
        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(iconCfg)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 15),
            iconView.heightAnchor.constraint(equalToConstant: 15),
        ])

        let row = NSStackView(views: [iconView, label])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 7
        row.translatesAutoresizingMaskIntoConstraints = false

        let maxPillW = min(visible.width - 48, 380)
        let pillW = min(ceil(label.frame.width) + 46, maxPillW)
        let pillH: CGFloat = 34
        let pillFrame = NSRect(
            x: round(visible.midX - pillW / 2),
            y: round(visible.maxY - pillH - 28),
            width: pillW,
            height: pillH
        )

        let panel = NSPanel(
            contentRect: pillFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.appearance = NSAppearance(named: .darkAqua)

        let bg = NSVisualEffectView(frame: NSRect(origin: .zero, size: pillFrame.size))
        bg.material = .hudWindow
        bg.blendingMode = .behindWindow
        bg.state = .active
        bg.wantsLayer = true
        bg.layer?.cornerRadius = pillH / 2
        bg.layer?.cornerCurve = .continuous
        bg.layer?.borderWidth = 0.75
        bg.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
        bg.addSubview(row)

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(greaterThanOrEqualTo: bg.leadingAnchor, constant: 13),
            row.trailingAnchor.constraint(lessThanOrEqualTo: bg.trailingAnchor, constant: -13),
            row.centerXAnchor.constraint(equalTo: bg.centerXAnchor),
            row.centerYAnchor.constraint(equalTo: bg.centerYAnchor),
        ])

        panel.contentView = bg
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        self.toastPanel = panel

        if LittyTheme.shouldReduceMotion {
            panel.alphaValue = 1
        } else {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.timingFunction = LittyTheme.easeOutCurve
                panel.animator().alphaValue = 1
            }
        }

        let work = DispatchWorkItem { [weak self, weak panel] in
            guard let self, let panel, self.toastPanel === panel else { return }
            if LittyTheme.shouldReduceMotion {
                panel.orderOut(nil)
                self.toastPanel = nil
            } else {
                NSAnimationContext.runAnimationGroup({ ctx in
                    ctx.duration = 0.18
                    ctx.timingFunction = LittyTheme.easeOutCurve
                    panel.animator().alphaValue = 0
                }, completionHandler: { [weak self, weak panel] in
                    MainActor.assumeIsolated {
                        panel?.orderOut(nil)
                        if self?.toastPanel === panel {
                            self?.toastPanel = nil
                        }
                    }
                })
            }
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    func dismiss() {
        hideWorkItem?.cancel()
        hideWorkItem = nil
        toastPanel?.orderOut(nil)
        toastPanel = nil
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
                alphaValue = isEnabled ? 1.0 : 0.40
                updateAppearance(animated: false)
            }
        }
    }

    private let trackLayer = CALayer()
    private let knobLayer = CALayer()
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var isPressed: Bool = false
    private var showKeyboardFocusRing: Bool = false

    override init(frame frameRect: NSRect) {
        super.init(frame: NSRect(x: 0, y: 0, width: 30, height: 17))
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false

        trackLayer.frame = CGRect(x: 0, y: 0, width: 30, height: 17)
        trackLayer.cornerRadius = 8.5
        trackLayer.cornerCurve = .continuous
        trackLayer.borderWidth = 0.5

        knobLayer.frame = CGRect(x: 2, y: 2, width: 13, height: 13)
        knobLayer.cornerRadius = 6.5
        knobLayer.shadowColor = NSColor.black.cgColor
        knobLayer.shadowOpacity = 0.28
        knobLayer.shadowRadius = 1.8
        knobLayer.shadowOffset = CGSize(width: 0, height: -0.6)

        layer?.addSublayer(trackLayer)
        layer?.addSublayer(knobLayer)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 30),
            heightAnchor.constraint(equalToConstant: 17),
        ])

        setAccessibilityElement(true)
        setAccessibilityRole(.checkBox)
        setAccessibilitySubrole(.switch)
        updateAppearance(animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var acceptsFirstResponder: Bool { isEnabled }

    override func accessibilityValue() -> Any? {
        NSNumber(value: isOn ? 1 : 0)
    }

    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        toggleAndNotify()
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard isEnabled else { super.keyDown(with: event); return }
        if event.keyCode == 49 || event.keyCode == 36 {
            toggleAndNotify()
        } else {
            super.keyDown(with: event)
        }
    }

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        showKeyboardFocusRing = (NSApp.currentEvent?.type == .keyDown)
        updateAppearance(animated: false)
        return ok
    }

    override func resignFirstResponder() -> Bool {
        let ok = super.resignFirstResponder()
        showKeyboardFocusRing = false
        updateAppearance(animated: false)
        return ok
    }

    func setOn(_ on: Bool, animated: Bool) {
        let changed = (on != isOn)
        isOn = on
        if !changed || !animated {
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
            isPressed = false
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
        if isPressed {
            isPressed = false
            updateAppearance(animated: true)
        } else {
            updateAppearance(animated: false)
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        showKeyboardFocusRing = false
        isPressed = true
        updateAppearance(animated: true)
    }

    override func mouseUp(with event: NSEvent) {
        guard isEnabled else { return }
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        isPressed = false
        if inside {
            toggleAndNotify()
        } else {
            updateAppearance(animated: true)
        }
    }

    private func toggleAndNotify() {
        isOn.toggle()
        LittyTheme.performHaptic(.generic)
        NSAccessibility.post(element: self, notification: .valueChanged)
        onToggle?(isOn)
    }

    private func updateAppearance(animated: Bool) {
        let dark = LittyTheme.isDark(effectiveAppearance)
        let knobW: CGFloat = isPressed ? 16.5 : 13.0
        let targetX: CGFloat = isOn ? (30.0 - 2.0 - knobW) : 2.0
        let bgColor: CGColor
        let borderColor: CGColor
        let knobColor: CGColor

        let isFocused = showKeyboardFocusRing && (window?.firstResponder === self)

        if isOn {
            bgColor = LittyTheme.monochromeActiveFill(dark: dark).cgColor
            borderColor = (isFocused ? LittyAccent.control.color(dark: dark) : LittyTheme.monochromeActiveFill(dark: dark)).cgColor
            knobColor = LittyTheme.monochromeActiveInk(dark: dark).cgColor
        } else {
            bgColor = (isHovered ? LittyTheme.surfaceHover(dark: dark) : LittyTheme.trackFill(dark: dark)).cgColor
            borderColor = (isFocused ? LittyAccent.control.color(dark: dark) : LittyTheme.hairline(dark: dark)).cgColor
            knobColor = (dark ? NSColor(white: 0.84, alpha: 1) : NSColor.white).cgColor
        }

        CATransaction.begin()
        if animated && !LittyTheme.shouldReduceMotion {
            CATransaction.setAnimationDuration(isPressed ? LittyTheme.pressDuration : LittyTheme.stateDuration)
            CATransaction.setAnimationTimingFunction(LittyTheme.easeOutCurve)
        } else {
            CATransaction.setDisableActions(true)
        }
        trackLayer.backgroundColor = bgColor
        trackLayer.borderColor = borderColor
        trackLayer.borderWidth = isFocused ? 1.25 : 0.5
        knobLayer.backgroundColor = knobColor
        knobLayer.frame = CGRect(x: targetX, y: 2, width: knobW, height: 13)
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
    private var rubberBandOffset: CGFloat = 0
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
        heightAnchor.constraint(equalToConstant: 18).isActive = true
        setAccessibilityElement(true)
        setAccessibilityRole(.slider)
        setAccessibilityLabel(mode == .batteryCap ? "Battery Charge Limit" : "Fan Speed")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { isInteractive }

    override func accessibilityValue() -> Any? {
        Int((thumbFraction * 100.0).rounded())
    }

    override func accessibilityMinValue() -> Any? {
        mode == .batteryCap ? 60 : 0
    }

    override func accessibilityMaxValue() -> Any? {
        mode == .batteryCap ? 90 : 100
    }

    override func keyDown(with event: NSEvent) {
        guard isInteractive else { super.keyDown(with: event); return }
        let delta: Int? = switch event.keyCode {
        case 123: -1
        case 124: +1
        default: nil
        }
        guard let stepDir = delta else {
            super.keyDown(with: event)
            return
        }
        switch mode {
        case .batteryCap:
            let cur = Int((thumbFraction * 100.0).rounded())
            let next = min(max(cur + stepDir * 5, 60), 90)
            thumbFraction = CGFloat(next) / 100.0
            isActive = true
            LittyTheme.performHaptic(.alignment)
            needsDisplay = true
            onPreviewValue?(Double(next))
            onCommitValue?(Double(next))
        case .fanSpeed:
            let cur = Int((thumbFraction * 100.0).rounded())
            let next = min(max(cur + stepDir * 10, 0), 100)
            thumbFraction = CGFloat(next) / 100.0
            fillFraction = thumbFraction
            isActive = next > 0
            LittyTheme.performHaptic(.alignment)
            needsDisplay = true
            onPreviewValue?(Double(next))
            onCommitValue?(Double(next))
        }
        NSAccessibility.post(element: self, notification: .valueChanged)
    }

    func update(fillFraction: CGFloat, thumbFraction: CGFloat, isActive: Bool, interactive: Bool) {
        let interactiveChanged = (self.isInteractive != interactive)
        self.isInteractive = interactive
        guard !isDragging else { return }
        let clampedFill = min(max(fillFraction, 0), 1)
        let clampedThumb = min(max(thumbFraction, 0), 1)
        if abs(clampedFill - self.fillFraction) > 0.002
            || abs(clampedThumb - self.thumbFraction) > 0.002
            || self.isActive != isActive
            || interactiveChanged
        {
            self.fillFraction = clampedFill
            self.thumbFraction = clampedThumb
            self.isActive = isActive
            self.rubberBandOffset = 0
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
            rubberBandOffset = 0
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
        rubberBandOffset = 0
        lastSnappedStep = nil
        if !isHovered { NSCursor.arrow.set() }
        needsDisplay = true
        let finalValue: Double = switch mode {
        case .batteryCap:
            Double(Int((thumbFraction * 100.0).rounded()))
        case .fanSpeed:
            Double((thumbFraction * 100.0).rounded())
        }
        if mode == .fanSpeed && finalValue <= 0.5 {
            isActive = false
            needsDisplay = true
        }
        NSAccessibility.post(element: self, notification: .valueChanged)
        onCommitValue?(finalValue)
    }

    private func updateDrag(from event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        let pad: CGFloat = 6.0
        let usable = max(1.0, bounds.width - pad * 2)
        let rawFrac = min(max((loc.x - pad) / usable, 0), 1)

        switch mode {
        case .batteryCap:
            let rawPct = Double(rawFrac) * 100.0
            let snapped = min(max(Int((rawPct / 5.0).rounded()) * 5, 60), 90)
            if rawPct < 60.0 {
                let over = CGFloat(rawPct - 60.0) / 100.0
                rubberBandOffset = (over * 0.16)
            } else if rawPct > 90.0 {
                let over = CGFloat(rawPct - 90.0) / 100.0
                rubberBandOffset = (over * 0.16)
            } else {
                rubberBandOffset = 0
            }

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
            rubberBandOffset = 0
            let rawPct = Int((Double(rawFrac) * 100.0).rounded())
            let pct = rawPct <= 3 ? 0 : rawPct
            if (pct == 0 || pct == 100) && lastSnappedStep != pct {
                LittyTheme.performHaptic(.alignment)
                lastSnappedStep = pct
            } else if pct > 0 && pct < 100 {
                lastSnappedStep = nil
            }
            thumbFraction = CGFloat(pct) / 100.0
            fillFraction = thumbFraction
            isActive = pct > 0
            needsDisplay = true
            onPreviewValue?(Double(pct))
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let dark = LittyTheme.isDark(effectiveAppearance)

        let pad: CGFloat = 6.0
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
            if mode == .batteryCap {
                if fillFraction <= 0.20 && !isActive {
                    fillColor = LittyAccent.caution.color(dark: dark)
                } else {
                    fillColor = LittyTheme.monochromeActiveFill(dark: dark).withAlphaComponent(isActive ? 0.44 : 0.56)
                }
            } else {
                fillColor = LittyTheme.monochromeActiveFill(dark: dark).withAlphaComponent(isActive ? 0.92 : 0.46)
            }
            ctx.addPath(CGPath(roundedRect: fillRect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.setFillColor(fillColor.cgColor)
            ctx.fillPath()
        }

        if mode == .batteryCap && isInteractive {
            let tickAlpha: CGFloat = (isDragging || isHovered) ? 0.34 : 0.22
            ctx.setFillColor(LittyTheme.monochromeActiveFill(dark: dark).withAlphaComponent(tickAlpha).cgColor)
            for pct in [60, 70, 80, 90] {
                let tx = trackRect.minX + trackW * (CGFloat(pct) / 100.0)
                let tickH: CGFloat = (pct == 60 || pct == 90) ? 8.5 : 6.0
                let tickRect = CGRect(x: tx - 0.6, y: (bounds.height - tickH) / 2, width: 1.2, height: tickH)
                ctx.fill(tickRect)
            }
        }

        if isInteractive || isActive {
            let knobD: CGFloat = (isDragging || isHovered) ? 12.2 : 10.6
            let visualFrac = min(max(thumbFraction + rubberBandOffset, 0.0), 1.0)
            let cx = trackRect.minX + trackW * visualFrac
            let knobRect = CGRect(x: cx - knobD / 2, y: (bounds.height - knobD) / 2, width: knobD, height: knobD)
            let knobAlpha: CGFloat = isActive ? 1.0 : (isHovered ? 0.85 : 0.48)
            let knobColor = LittyTheme.monochromeActiveFill(dark: dark).withAlphaComponent(knobAlpha)

            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -0.6), blur: 2.8, color: NSColor.black.withAlphaComponent(0.38).cgColor)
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
    private let thumbLayer = CALayer()
    private let specularTopLayer = CALayer()
    private let stack = NSStackView()

    var selection: Selection? {
        didSet {
            if selection != oldValue {
                firstButton.isSelectedSegment = (selection == .first)
                secondButton.isSelectedSegment = (selection == .second)
                updateThumbLayout(animated: true)
            }
        }
    }

    init(firstTitle: String, secondTitle: String, onSelect: @escaping (Selection) -> Void) {
        self.onSelect = onSelect
        self.firstButton = MiniModeSegmentButton(title: firstTitle)
        self.secondButton = MiniModeSegmentButton(title: secondTitle)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6.5
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.75
        translatesAutoresizingMaskIntoConstraints = false

        thumbLayer.cornerRadius = 4.5
        thumbLayer.cornerCurve = .continuous
        thumbLayer.shadowColor = NSColor.black.cgColor
        thumbLayer.shadowOffset = CGSize(width: 0, height: -0.6)
        thumbLayer.shadowRadius = 1.6
        layer?.addSublayer(thumbLayer)

        specularTopLayer.frame = CGRect(x: 2, y: 0, width: 10, height: 0.75)
        thumbLayer.addSublayer(specularTopLayer)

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

        stack.orientation = .horizontal
        stack.distribution = .fill
        stack.spacing = 1.5
        stack.addArrangedSubview(firstButton)
        stack.addArrangedSubview(secondButton)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 21),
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

    override func layout() {
        super.layout()
        stack.layoutSubtreeIfNeeded()
        updateThumbLayout(animated: false)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        DispatchQueue.main.async { [weak self] in
            self?.stack.layoutSubtreeIfNeeded()
            self?.updateThumbLayout(animated: false)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    private func updateThumbLayout(animated: Bool) {
        guard bounds.width > 4, bounds.height > 4 else { return }
        let targetView: NSView? = switch selection {
        case .first: firstButton
        case .second: secondButton
        case nil: nil
        }

        CATransaction.begin()
        if animated && !LittyTheme.shouldReduceMotion {
            CATransaction.setAnimationDuration(LittyTheme.glideDuration)
            CATransaction.setAnimationTimingFunction(LittyTheme.easeOutCurve)
        } else {
            CATransaction.setDisableActions(true)
        }
        if let targetView {
            let rect = convert(targetView.bounds, from: targetView)
            thumbLayer.frame = rect
            thumbLayer.opacity = 1.0
            specularTopLayer.frame = CGRect(x: 2, y: rect.height - 0.75, width: max(0, rect.width - 4), height: 0.75)
        } else {
            thumbLayer.opacity = 0.0
        }
        CATransaction.commit()
    }

    private func updateColors() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = LittyTheme.surfaceElevated(dark: dark).cgColor
            layer?.borderColor = LittyTheme.hairline(dark: dark).cgColor
            thumbLayer.backgroundColor = (dark ? NSColor(white: 1.0, alpha: 0.17) : NSColor.white).cgColor
            thumbLayer.shadowOpacity = dark ? 0.24 : 0.12
            specularTopLayer.backgroundColor = LittyTheme.specularTopEdge(dark: dark).cgColor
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
        layer?.cornerRadius = 4.5
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        label.stringValue = title
        label.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        label.alignment = .center
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 5.5),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5.5),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        setAccessibilityElement(true)
        setAccessibilityRole(.radioButton)
        setAccessibilityLabel(title)
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var acceptsFirstResponder: Bool { true }
    override func accessibilityValue() -> Any? { NSNumber(value: isSelectedSegment ? 1 : 0) }
    override func accessibilityPerformPress() -> Bool { onClick?(); return true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49 || event.keyCode == 36 { onClick?() } else { super.keyDown(with: event) }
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

    override func mouseEntered(with event: NSEvent) { isHovered = true; updateColors() }
    override func mouseExited(with event: NSEvent) { isHovered = false; isPressed = false; updateColors() }
    override func mouseDown(with event: NSEvent) { isPressed = true; updateColors() }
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
                layer?.backgroundColor = NSColor.clear.cgColor
                label.font = NSFont.systemFont(ofSize: 10, weight: .semibold)
                label.textColor = .labelColor
            } else {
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
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let shortcutLabel = NSTextField(labelWithString: "")
    private let sheenLayer = CAGradientLayer()
    private let topEdgeLayer = CALayer()
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var isPressed: Bool = false

    var isEnabled: Bool = true {
        didSet {
            guard isEnabled != oldValue else { return }
            if !isEnabled {
                isHovered = false
                isPressed = false
                layer?.removeAnimation(forKey: "littyTilePress")
                layer?.transform = CATransform3DIdentity
            }
            alphaValue = isEnabled ? 1.0 : 0.38
            updateColors()
        }
    }

    init(title: String, shortcut: String, symbolName: String, onClick: @escaping () -> Void) {
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = LittyTheme.buttonRadius
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.75
        layer?.masksToBounds = true
        translatesAutoresizingMaskIntoConstraints = false

        sheenLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        sheenLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        layer?.addSublayer(sheenLayer)
        layer?.addSublayer(topEdgeLayer)

        let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: title)?
            .withSymbolConfiguration(cfg)
        iconView.contentTintColor = .secondaryLabelColor
        iconView.imageAlignment = .alignCenter
        iconView.imageScaling = .scaleProportionallyDown
        iconView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.stringValue = title
        titleLabel.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        titleLabel.textColor = .labelColor
        titleLabel.alignment = .center

        shortcutLabel.font = LittyTheme.compactShortcutFont
        shortcutLabel.textColor = .tertiaryLabelColor
        shortcutLabel.alignment = .center
        applyShortcut(shortcut)

        let stack = NSStackView(views: [iconView, titleLabel, shortcutLabel])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 2.5
        stack.setCustomSpacing(5, after: iconView)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 62),
            iconView.widthAnchor.constraint(equalToConstant: 16),
            iconView.heightAnchor.constraint(equalToConstant: 15),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -0.5),
        ])

        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Capture \(title)")
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var acceptsFirstResponder: Bool { isEnabled }
    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        onClick()
        return true
    }
    override func keyDown(with event: NSEvent) {
        guard isEnabled else { super.keyDown(with: event); return }
        if event.keyCode == 49 || event.keyCode == 36 { onClick() } else { super.keyDown(with: event) }
    }

    func setShortcut(_ shortcut: String) {
        applyShortcut(shortcut)
    }

    private func applyShortcut(_ shortcut: String) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        shortcutLabel.attributedStringValue = NSAttributedString(
            string: shortcut,
            attributes: [
                .font: LittyTheme.compactShortcutFont,
                .kern: 1.0,
                .paragraphStyle: paragraph,
            ]
        )
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sheenLayer.frame = bounds
        topEdgeLayer.frame = CGRect(x: 4, y: bounds.height - 0.75, width: max(0, bounds.width - 8), height: 0.75)
        CATransaction.commit()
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
        layer.add(anim, forKey: "littyTilePress")
    }

    private func updateColors() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if isPressed {
                sheenLayer.colors = nil
                layer?.backgroundColor = LittyTheme.surfacePressed(dark: dark).cgColor
                layer?.borderColor = LittyTheme.hairlineStrong(dark: dark).cgColor
                iconView.contentTintColor = .labelColor
            } else if isHovered {
                if dark {
                    sheenLayer.colors = [
                        NSColor(white: 1.0, alpha: 0.12).cgColor,
                        NSColor(white: 1.0, alpha: 0.07).cgColor,
                    ]
                } else {
                    sheenLayer.colors = [
                        NSColor(white: 1.0, alpha: 0.96).cgColor,
                        NSColor(white: 0.95, alpha: 0.88).cgColor,
                    ]
                }
                layer?.backgroundColor = NSColor.clear.cgColor
                layer?.borderColor = LittyTheme.hairlineStrong(dark: dark).cgColor
                iconView.contentTintColor = .labelColor
            } else {
                if dark {
                    sheenLayer.colors = [
                        NSColor(white: 1.0, alpha: 0.075).cgColor,
                        NSColor(white: 1.0, alpha: 0.042).cgColor,
                    ]
                } else {
                    sheenLayer.colors = [
                        NSColor(white: 1.0, alpha: 0.82).cgColor,
                        NSColor(white: 0.96, alpha: 0.65).cgColor,
                    ]
                }
                layer?.backgroundColor = NSColor.clear.cgColor
                layer?.borderColor = LittyTheme.hairline(dark: dark).cgColor
                iconView.contentTintColor = .secondaryLabelColor
            }
            topEdgeLayer.backgroundColor = LittyTheme.specularTopEdge(dark: dark)
                .withAlphaComponent(dark ? (isHovered ? 0.22 : 0.14) : 0.90).cgColor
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

        setAccessibilityElement(true)
        setAccessibilityRole(.popUpButton)
        setAccessibilityLabel("Lid-Closed Awake Duration")
        select(value: initialValue)
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var acceptsFirstResponder: Bool { true }
    override func accessibilityValue() -> Any? { titleLabel.stringValue }
    override func accessibilityPerformPress() -> Bool { showMenu(); return true }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49 || event.keyCode == 36 { showMenu() } else { super.keyDown(with: event) }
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

    override func mouseEntered(with event: NSEvent) { isHovered = true; updateColors() }
    override func mouseExited(with event: NSEvent) { isHovered = false; updateColors() }
    override func mouseDown(with event: NSEvent) { showMenu() }

    private func showMenu() {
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

    override func mouseEntered(with event: NSEvent) { isHovered = true; updateTint() }
    override func mouseExited(with event: NSEvent) { isHovered = false; updateTint() }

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
    private let iconView: NSImageView?
    private let titleLabel = NSTextField(labelWithString: "")
    private let trailingLabel = NSTextField(labelWithString: "")
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var isPressed: Bool = false
    private var accent: LittyAccent?

    init(
        title: String,
        trailing: String,
        symbolName: String? = nil,
        accent: LittyAccent? = nil,
        onClick: @escaping () -> Void
    ) {
        self.onClick = onClick
        self.accent = accent

        if let symbolName {
            let iv = NSImageView()
            let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .regular)
            iv.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
                .withSymbolConfiguration(cfg)
            self.iconView = iv
        } else {
            self.iconView = nil
        }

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

        var views: [NSView] = []
        if let iconView { views.append(iconView) }
        views.append(contentsOf: [titleLabel, spacer, trailingLabel])

        let row = NSStackView(views: views)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 7
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 29),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var acceptsFirstResponder: Bool { true }
    override func accessibilityPerformPress() -> Bool { onClick(); return true }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49 || event.keyCode == 36 { onClick() } else { super.keyDown(with: event) }
    }

    func update(title: String? = nil, trailing: String? = nil, accent: LittyAccent? = nil) {
        if let title {
            titleLabel.stringValue = title
            setAccessibilityLabel(title)
        }
        if let trailing {
            trailingLabel.stringValue = trailing
        }
        self.accent = accent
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
            isPressed = false
            updateColors()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true; updateColors() }
    override func mouseExited(with event: NSEvent) { isHovered = false; isPressed = false; updateColors() }
    override func mouseDown(with event: NSEvent) { isPressed = true; updateColors() }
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
            if let accent {
                let c = accent.color(dark: dark)
                iconView?.contentTintColor = c
                titleLabel.textColor = c
                trailingLabel.textColor = c.withAlphaComponent(0.85)
            } else {
                iconView?.contentTintColor = isHovered ? .labelColor : .secondaryLabelColor
                titleLabel.textColor = .labelColor
                trailingLabel.textColor = isHovered ? .secondaryLabelColor : .tertiaryLabelColor
            }
        }
    }
}

final class LittySegmentedTabs: NSView {
    private let onSelect: (Int) -> Void
    private var buttons: [SegmentTabButton] = []
    private let stack = NSStackView()
    private let thumbLayer = CALayer()
    private let topEdgeLayer = CALayer()
    private(set) var selectedIndex: Int = 0

    init(titles: [String], onSelect: @escaping (Int) -> Void) {
        self.onSelect = onSelect
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8.5
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.75
        translatesAutoresizingMaskIntoConstraints = false

        thumbLayer.cornerRadius = 6.5
        thumbLayer.cornerCurve = .continuous
        thumbLayer.shadowColor = NSColor.black.cgColor
        thumbLayer.shadowOffset = CGSize(width: 0, height: -0.6)
        thumbLayer.shadowRadius = 2.0
        layer?.addSublayer(thumbLayer)
        thumbLayer.addSublayer(topEdgeLayer)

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
            heightAnchor.constraint(equalToConstant: 29),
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

    override func layout() {
        super.layout()
        stack.layoutSubtreeIfNeeded()
        updateThumbLayout(animated: false)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        DispatchQueue.main.async { [weak self] in
            self?.stack.layoutSubtreeIfNeeded()
            self?.updateThumbLayout(animated: false)
        }
    }

    func select(index: Int, notify: Bool) {
        guard buttons.indices.contains(index) else { return }
        selectedIndex = index
        for (i, b) in buttons.enumerated() {
            b.isSelectedTab = (i == index)
        }
        updateThumbLayout(animated: notify)
        if notify {
            LittyTheme.performHaptic(.generic)
            onSelect(index)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    private func updateThumbLayout(animated: Bool) {
        guard buttons.indices.contains(selectedIndex), bounds.width > 4 else { return }
        let target = buttons[selectedIndex]
        let rect = convert(target.bounds, from: target)
        guard rect.width > 0 else { return }

        CATransaction.begin()
        if animated && !LittyTheme.shouldReduceMotion {
            CATransaction.setAnimationDuration(LittyTheme.glideDuration)
            CATransaction.setAnimationTimingFunction(LittyTheme.easeOutCurve)
        } else {
            CATransaction.setDisableActions(true)
        }
        thumbLayer.frame = rect
        topEdgeLayer.frame = CGRect(x: 3, y: rect.height - 0.75, width: max(0, rect.width - 6), height: 0.75)
        CATransaction.commit()
    }

    private func updateColors() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = LittyTheme.surfaceElevated(dark: dark).cgColor
            layer?.borderColor = LittyTheme.hairline(dark: dark).cgColor
            thumbLayer.backgroundColor = (dark ? NSColor(white: 1.0, alpha: 0.145) : NSColor.white).cgColor
            thumbLayer.shadowOpacity = dark ? 0.24 : 0.10
            topEdgeLayer.backgroundColor = LittyTheme.specularTopEdge(dark: dark).cgColor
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
        layer?.cornerRadius = 6.5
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

        setAccessibilityElement(true)
        setAccessibilityRole(.radioButton)
        setAccessibilityLabel(title)
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var acceptsFirstResponder: Bool { true }
    override func accessibilityValue() -> Any? { NSNumber(value: isSelectedTab ? 1 : 0) }
    override func accessibilityPerformPress() -> Bool { onClick(); return true }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49 || event.keyCode == 36 { onClick() } else { super.keyDown(with: event) }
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

    override func mouseEntered(with event: NSEvent) { isHovered = true; updateColors() }
    override func mouseExited(with event: NSEvent) { isHovered = false; updateColors() }
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onClick()
        }
    }

    private func updateColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.clear.cgColor
            label.textColor = isSelectedTab ? .labelColor : (isHovered ? .labelColor : .secondaryLabelColor)
        }
    }
}

final class LittyCardView: NSView {
    private let topEdgeLayer = CALayer()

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
        layer?.masksToBounds = true
        layer?.addSublayer(topEdgeLayer)
        updateAppearanceColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topEdgeLayer.frame = CGRect(x: 6, y: bounds.height - 0.75, width: max(0, bounds.width - 12), height: 0.75)
        CATransaction.commit()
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
                layer?.backgroundColor = c.withAlphaComponent(dark ? 0.13 : 0.09).cgColor
                layer?.borderColor = c.withAlphaComponent(dark ? 0.30 : 0.24).cgColor
                topEdgeLayer.backgroundColor = c.withAlphaComponent(dark ? 0.35 : 0.25).cgColor
            } else {
                layer?.backgroundColor = LittyTheme.surfaceElevated(dark: dark).cgColor
                layer?.borderColor = LittyTheme.hairline(dark: dark).cgColor
                topEdgeLayer.backgroundColor = LittyTheme.specularTopEdge(dark: dark)
                    .withAlphaComponent(dark ? 0.12 : 0.85).cgColor
            }
        }
    }
}

final class LittyKeycapClusterView: NSView {
    enum Token {
        case key(String)
        case separator(String)
        case text(String)
    }

    private let stack = NSStackView()

    convenience init(keycaps: [String]) {
        self.init(tokens: keycaps.map { .key($0) })
    }

    init(tokens: [Token]) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 3
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        setTokens(tokens)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func setTokens(_ tokens: [Token]) {
        for v in stack.arrangedSubviews {
            stack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }
        for token in tokens {
            switch token {
            case let .key(cap):
                stack.addArrangedSubview(KeycapBadgeView(symbol: cap))
            case let .separator(sym):
                let lbl = NSTextField(labelWithString: sym)
                lbl.font = NSFont.systemFont(ofSize: 10.5, weight: .regular)
                lbl.textColor = .tertiaryLabelColor
                stack.addArrangedSubview(lbl)
            case let .text(str):
                let lbl = NSTextField(labelWithString: str)
                lbl.font = NSFont.systemFont(ofSize: 11, weight: .regular)
                lbl.textColor = .secondaryLabelColor
                stack.addArrangedSubview(lbl)
            }
        }
    }
}

private final class KeycapBadgeView: NSView {
    private let label = NSTextField(labelWithString: "")
    private let topEdge = CALayer()

    init(symbol: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 5
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.75
        layer?.masksToBounds = true
        layer?.addSublayer(topEdge)
        translatesAutoresizingMaskIntoConstraints = false

        label.stringValue = symbol
        label.font = NSFont.systemFont(ofSize: 10.5, weight: .medium)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 19),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 20),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 5),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topEdge.frame = CGRect(x: 2, y: bounds.height - 0.75, width: max(0, bounds.width - 4), height: 0.75)
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    private func updateColors() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = (dark ? NSColor(white: 1.0, alpha: 0.085) : NSColor(white: 1.0, alpha: 0.90)).cgColor
            layer?.borderColor = LittyTheme.hairlineStrong(dark: dark).cgColor
            topEdge.backgroundColor = LittyTheme.specularTopEdge(dark: dark).cgColor
            label.textColor = .labelColor
        }
    }
}

final class LittyTactileButton: NSView {
    enum Style {
        case compactPill(title: String, hoverAccent: LittyAccent? = nil)
        case primaryPill(title: String)
        case plainText(
            title: String,
            symbolName: String? = nil,
            accent: LittyAccent? = nil,
            hoverAccent: LittyAccent? = nil,
            pillBackground: Bool = false
        )
    }

    private let style: Style
    private let onClick: () -> Void
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var isPressed: Bool = false
    private let titleLabel = NSTextField(labelWithString: "")
    private var iconView: NSImageView?

    var isEnabled: Bool = true {
        didSet {
            if !isEnabled {
                isHovered = false
                isPressed = false
                layer?.removeAnimation(forKey: "littyPress")
                layer?.transform = CATransform3DIdentity
            }
            alphaValue = isEnabled ? 1.0 : 0.50
            updateColors()
        }
    }

    var titleText: String = "" {
        didSet {
            titleLabel.stringValue = titleText
            setAccessibilityLabel(titleText)
        }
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
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(titleText)
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var acceptsFirstResponder: Bool { isEnabled }
    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        onClick()
        return true
    }
    override func keyDown(with event: NSEvent) {
        guard isEnabled else { super.keyDown(with: event); return }
        if event.keyCode == 49 || event.keyCode == 36 { onClick() } else { super.keyDown(with: event) }
    }

    private func setupContent() {
        switch style {
        case let .compactPill(title, _):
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
                heightAnchor.constraint(equalToConstant: 22),
                titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
                titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9),
                titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])

        case let .primaryPill(title):
            layer?.cornerRadius = LittyTheme.pillRadius
            layer?.borderWidth = 0
            titleText = title
            titleLabel.stringValue = title
            titleLabel.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
            titleLabel.alignment = .center
            titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
            titleLabel.setContentHuggingPriority(.required, for: .horizontal)
            titleLabel.translatesAutoresizingMaskIntoConstraints = false
            addSubview(titleLabel)
            setContentCompressionResistancePriority(.required, for: .horizontal)
            setContentHuggingPriority(.required, for: .horizontal)
            NSLayoutConstraint.activate([
                heightAnchor.constraint(equalToConstant: 24),
                titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 11),
                titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -11),
                titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])

        case let .plainText(title, symbolName, accent, _, pillBackground):
            layer?.cornerRadius = pillBackground ? 6 : 5
            layer?.borderWidth = 0
            titleText = title
            titleLabel.stringValue = title
            titleLabel.font = NSFont.systemFont(
                ofSize: pillBackground ? 10.5 : 11.5,
                weight: (accent != nil || pillBackground) ? .medium : .regular
            )
            titleLabel.textColor = .tertiaryLabelColor
            titleLabel.translatesAutoresizingMaskIntoConstraints = false

            if let symbolName {
                let iv = NSImageView()
                let cfg = NSImage.SymbolConfiguration(pointSize: 11, weight: .regular)
                iv.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
                    .withSymbolConfiguration(cfg)
                iv.contentTintColor = .tertiaryLabelColor
                iv.translatesAutoresizingMaskIntoConstraints = false
                iconView = iv

                let row = NSStackView(views: [iv, titleLabel])
                row.orientation = .horizontal
                row.alignment = .centerY
                row.spacing = 4.5
                row.translatesAutoresizingMaskIntoConstraints = false
                addSubview(row)
                NSLayoutConstraint.activate([
                    heightAnchor.constraint(equalToConstant: 22),
                    row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
                    row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
                    row.centerYAnchor.constraint(equalTo: centerYAnchor),
                ])
            } else {
                addSubview(titleLabel)
                let padX: CGFloat = pillBackground ? 7 : 6
                NSLayoutConstraint.activate([
                    heightAnchor.constraint(equalToConstant: 22),
                    titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: padX),
                    titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -padX),
                    titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
                ])
            }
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
            case let .compactPill(_, hoverAccent):
                if let hoverAccent, (isHovered || isPressed) {
                    let c = hoverAccent.color(dark: dark)
                    layer?.backgroundColor = c.withAlphaComponent(isPressed ? (dark ? 0.22 : 0.16) : (dark ? 0.14 : 0.09)).cgColor
                    layer?.borderColor = c.withAlphaComponent(dark ? 0.42 : 0.30).cgColor
                    titleLabel.textColor = c
                } else {
                    if isPressed {
                        layer?.backgroundColor = LittyTheme.surfacePressed(dark: dark).cgColor
                    } else if isHovered {
                        layer?.backgroundColor = LittyTheme.surfaceControlHover(dark: dark).cgColor
                    } else {
                        layer?.backgroundColor = LittyTheme.surfaceControl(dark: dark).cgColor
                    }
                    layer?.borderColor = (isHovered ? LittyTheme.hairlineStrong(dark: dark) : LittyTheme.hairline(dark: dark)).cgColor
                    titleLabel.textColor = .labelColor
                }

            case .primaryPill:
                let base = LittyTheme.monochromeActiveFill(dark: dark)
                layer?.backgroundColor = base.withAlphaComponent(isPressed ? 0.80 : (isHovered ? 0.92 : 1.0)).cgColor
                titleLabel.textColor = LittyTheme.monochromeActiveInk(dark: dark)

            case let .plainText(_, _, accent, hoverAccent, pillBackground):
                if pillBackground, let accent {
                    let c = accent.color(dark: dark)
                    layer?.backgroundColor = c.withAlphaComponent(isHovered ? (dark ? 0.22 : 0.18) : (dark ? 0.13 : 0.10)).cgColor
                    titleLabel.textColor = c
                    iconView?.contentTintColor = c
                } else {
                    layer?.backgroundColor = (isHovered ? LittyTheme.surfaceHover(dark: dark) : NSColor.clear).cgColor
                    let ink: NSColor
                    if let accent {
                        ink = accent.color(dark: dark)
                    } else if isHovered, let hoverAccent {
                        ink = hoverAccent.color(dark: dark)
                    } else {
                        ink = isHovered ? .labelColor : .tertiaryLabelColor
                    }
                    titleLabel.textColor = ink
                    iconView?.contentTintColor = ink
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
