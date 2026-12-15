import AppKit
import QuartzCore

// MARK: - Semantic Status Accent

/// Semantic color tokens used strictly to signal live active overrides, permissions, or warnings.
/// Idle chrome always stays calm monochrome.
enum LittyAccent: Equatable {
    case nominal  // Battery Charge Limit active · Permission granted
    case caution  // Lid-Closed Awake active · Needs approval · Warm thermal
    case control  // Manual Fan active · Active tool / toggle
    case danger   // Thermal ceiling >= 90 C · Destructive action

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

// MARK: - Central Design Tokens (v2.0 — Pure Apple Native)

enum LittyTheme {
    // Geometry (4pt base grid)
    static let popoverWidth: CGFloat = 304
    static let outerPadding: CGFloat = 14
    static let cardRadius: CGFloat = 10
    static let buttonRadius: CGFloat = 7
    static let pillRadius: CGFloat = 6
    static let keycapRadius: CGFloat = 4.5

    // Motion (Emil Kowalski & Apple HIG — fast ease-out, never ease-in)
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

    // Adaptive Surface & Border Colors
    static func surfaceCard(dark: Bool) -> NSColor {
        if shouldReduceTransparency {
            return dark ? NSColor(white: 0.17, alpha: 1.0) : NSColor(white: 0.94, alpha: 1.0)
        }
        return dark ? NSColor(white: 1.0, alpha: 0.052) : NSColor(white: 0.0, alpha: 0.036)
    }

    static func surfaceCardHover(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.088) : NSColor(white: 0.0, alpha: 0.062)
    }

    static func surfaceCardPressed(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.135) : NSColor(white: 0.0, alpha: 0.095)
    }

    static func surfaceControl(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.078) : NSColor(white: 1.0, alpha: 0.86)
    }

    static func surfaceControlHover(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.13) : NSColor(white: 1.0, alpha: 0.98)
    }

    static func hairline(dark: Bool) -> NSColor {
        let boost: CGFloat = shouldIncreaseContrast ? 0.09 : 0.0
        return dark
            ? NSColor(white: 1.0, alpha: 0.09 + boost)
            : NSColor(white: 0.0, alpha: 0.085 + boost)
    }

    static func hairlineStrong(dark: Bool) -> NSColor {
        dark ? NSColor(white: 1.0, alpha: 0.17) : NSColor(white: 0.0, alpha: 0.14)
    }

    // Typography (Native SF Pro — including crisp Apple modifier glyphs ⌘ ⇧ ⌃ ⌥ ↵!)
    static let blockTitleFont = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
    static let rowTitleFont = NSFont.systemFont(ofSize: 12.5, weight: .regular)
    static let rowTitleMediumFont = NSFont.systemFont(ofSize: 12.5, weight: .medium)
    static let rowSubFont = NSFont.systemFont(ofSize: 11, weight: .regular)
    static let monoValueFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    static let shortcutFont = NSFont.systemFont(ofSize: 11.5, weight: .regular)
    static let microBadgeFont = NSFont.systemFont(ofSize: 10, weight: .semibold)

    static func attributed(
        _ string: String,
        font: NSFont,
        color: NSColor,
        tracking: CGFloat = 0
    ) -> NSAttributedString {
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
        ]
        if tracking != 0 {
            attrs[.kern] = tracking
        }
        return NSAttributedString(string: string, attributes: attrs)
    }

    /// Canonical vector renderer for Litty's I-1 ("Sharp Classic" Gauge Arc) brand mark.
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

// MARK: - Brand Mark View

final class LittyBrandMarkView: NSView {
    init(size: CGFloat = 17) {
        super.init(frame: NSRect(x: 0, y: 0, width: size, height: size))
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: size),
            heightAnchor.constraint(equalToConstant: size),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        LittyTheme.drawBrandMark(in: ctx, rect: bounds, color: NSColor.labelColor.cgColor)
    }
}

// MARK: - Interactive Visual Battery Cap Bar

/// Direct-manipulation visual battery gauge (`16 pt` hit target, `7 pt` bar).
/// Drag anywhere along the bar to snap Charge Limit in 5% steps (60%–90%) and commit on release.
final class LittyBatteryBarView: NSView {
    var onPreviewLimit: ((Int) -> Void)?
    var onCommitLimit: ((Int) -> Void)?

    private var chargeFraction: CGFloat = 0
    private var limitPercent: Int = 80
    private var isLimitActive: Bool = false
    private var isInteractive: Bool = false
    private(set) var isDragging: Bool = false
    private var isHovered: Bool = false
    private var trackingArea: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 16).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isOpaque: Bool { false }

    func update(chargePercent: Int?, limitPercent: Int, isLimitActive: Bool, interactive: Bool) {
        self.isInteractive = interactive
        guard !isDragging else { return }
        let nextCharge = chargePercent.map { CGFloat(min(max($0, 0), 100)) / 100.0 } ?? 0
        let nextLimit = min(max(limitPercent, 60), 90)
        if abs(nextCharge - chargeFraction) > 0.001
            || nextLimit != self.limitPercent
            || self.isLimitActive != isLimitActive
        {
            self.chargeFraction = nextCharge
            self.limitPercent = nextLimit
            self.isLimitActive = isLimitActive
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
        isLimitActive = true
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
        if !isHovered { NSCursor.arrow.set() }
        needsDisplay = true
        onCommitLimit?(limitPercent)
    }

    private func updateDrag(from event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        let rawPct = (Double(loc.x) / max(1.0, Double(bounds.width))) * 100.0
        let snapped = Int((rawPct / 5.0).rounded()) * 5
        let clamped = min(max(snapped, 60), 90)
        if clamped != limitPercent || !isLimitActive {
            limitPercent = clamped
            isLimitActive = true
            needsDisplay = true
            onPreviewLimit?(clamped)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let dark = LittyTheme.isDark(effectiveAppearance)

        let barH: CGFloat = 7
        let barRect = CGRect(x: 0, y: (bounds.height - barH) / 2, width: bounds.width, height: barH)
        let radius = barH / 2

        // Background track
        let trackColor = dark ? NSColor(white: 1, alpha: 0.10) : NSColor(white: 0, alpha: 0.09)
        ctx.addPath(CGPath(roundedRect: barRect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.setFillColor(trackColor.cgColor)
        ctx.fillPath()

        // Active charge fill
        if chargeFraction > 0.005 {
            let fillW = max(barH, barRect.width * chargeFraction)
            let fillRect = CGRect(x: barRect.minX, y: barRect.minY, width: fillW, height: barH)
            let fillColor: NSColor
            if isLimitActive {
                fillColor = LittyAccent.nominal.color(dark: dark)
            } else if chargeFraction <= 0.20 {
                fillColor = LittyAccent.caution.color(dark: dark)
            } else {
                fillColor = dark ? NSColor(white: 0.88, alpha: 1) : NSColor(white: 0.22, alpha: 1)
            }
            ctx.addPath(CGPath(roundedRect: fillRect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.setFillColor(fillColor.cgColor)
            ctx.fillPath()
        }

        // Draggable vertical cap handle (visible when limit is active OR subtly previewed on hover)
        if isLimitActive || (isInteractive && isHovered) {
            let limitFrac = CGFloat(limitPercent) / 100.0
            let tickW: CGFloat = (isDragging || isHovered) ? 4.0 : 3.0
            let tickH: CGFloat = (isDragging || isHovered) ? 14.0 : 12.0
            let tickX = min(max(tickW / 2, barRect.minX + barRect.width * limitFrac), bounds.width - tickW / 2)
            let tickRect = CGRect(x: tickX - tickW / 2, y: (bounds.height - tickH) / 2, width: tickW, height: tickH)
            let alpha: CGFloat = isLimitActive ? 1.0 : 0.45
            let tickColor = (dark ? NSColor.white : NSColor(white: 0.12, alpha: 1)).withAlphaComponent(alpha)
            ctx.addPath(CGPath(roundedRect: tickRect, cornerWidth: tickW / 2, cornerHeight: tickW / 2, transform: nil))
            ctx.setFillColor(tickColor.cgColor)
            ctx.fillPath()
        }
    }
}

// MARK: - Minimal Native Duration Pill (Popup Menu without chunky NSPopUpButton chrome)

final class LittyDurationPillButton: NSView {
    struct Option {
        let title: String
        let value: Int
    }

    private let options: [Option]
    private let onSelect: (Int) -> Void
    private var selectedValue: Int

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
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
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
            layer?.backgroundColor = isHovered
                ? LittyTheme.surfaceCardHover(dark: dark).cgColor
                : NSColor.clear.cgColor
            titleLabel.textColor = isHovered ? .labelColor : .secondaryLabelColor
            chevronView.contentTintColor = isHovered ? .secondaryLabelColor : .tertiaryLabelColor
        }
    }
}

// MARK: - Apple Control Center Capsule Slider (Fans)

/// Authentic macOS Control Center-style filled capsule slider (24pt tall).
/// Drag anywhere to set Manual fan speed with continuous 1:1 visual tracking and commit on mouse-up.
final class LittyCapsuleSlider: NSView {
    var onCommitPercent: ((Double) -> Void)?

    private var currentPercent: Double = 0
    private var isManualMode: Bool = false
    private var displayLabel: String = "0 RPM"
    private(set) var isDragging: Bool = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 24).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isOpaque: Bool { false }

    func update(percent: Double, isManual: Bool, label: String) {
        guard !isDragging else { return }
        let clamped = min(max(percent, 0), 100)
        if abs(clamped - currentPercent) > 0.2 || isManual != isManualMode || label != displayLabel {
            currentPercent = clamped
            isManualMode = isManual
            displayLabel = label
            needsDisplay = true
        }
    }

    override func mouseDown(with event: NSEvent) {
        isDragging = true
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
        onCommitPercent?(currentPercent.rounded())
    }

    private func updateDrag(from event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        let frac = min(max(loc.x / max(1, bounds.width), 0), 1)
        currentPercent = (Double(frac) * 100.0).rounded()
        isManualMode = true
        displayLabel = "\(Int(currentPercent))%"
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let dark = LittyTheme.isDark(effectiveAppearance)
        let h = bounds.height
        let r = h / 2

        // Outer capsule track
        let trackFill = dark ? NSColor(white: 1, alpha: 0.085) : NSColor(white: 0, alpha: 0.075)
        let trackBorder = LittyTheme.hairline(dark: dark)
        ctx.addPath(CGPath(roundedRect: bounds, cornerWidth: r, cornerHeight: r, transform: nil))
        ctx.setFillColor(trackFill.cgColor)
        ctx.fillPath()
        ctx.addPath(CGPath(roundedRect: bounds.insetBy(dx: 0.375, dy: 0.375), cornerWidth: r, cornerHeight: r, transform: nil))
        ctx.setStrokeColor(trackBorder.cgColor)
        ctx.setLineWidth(0.75)
        ctx.strokePath()

        // Active fill bar
        let fraction = CGFloat(currentPercent / 100.0)
        let showFill = isManualMode || fraction > 0.02
        if showFill {
            let fillW = max(h, bounds.width * fraction)
            let fillRect = CGRect(x: 0, y: 0, width: fillW, height: h)
            let fillColor = isManualMode
                ? LittyAccent.control.color(dark: dark)
                : (dark ? NSColor(white: 1, alpha: 0.22) : NSColor(white: 0, alpha: 0.16))
            ctx.addPath(CGPath(roundedRect: fillRect, cornerWidth: r, cornerHeight: r, transform: nil))
            ctx.setFillColor(fillColor.cgColor)
            ctx.fillPath()
        }

        // Left fan SF Symbol
        let iconColor: NSColor = isManualMode ? .white : .secondaryLabelColor
        let cfg = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [iconColor]))
        if let img = NSImage(systemSymbolName: "fan", accessibilityDescription: "Fans")?.withSymbolConfiguration(cfg) {
            let sz = img.size
            img.draw(in: NSRect(x: 7, y: (h - sz.height) / 2, width: sz.width, height: sz.height))
        }

        // Right tabular RPM / % readout
        let textColor: NSColor = (isManualMode && fraction > 0.78) ? .white : .secondaryLabelColor
        let attr = LittyTheme.attributed(
            displayLabel,
            font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold),
            color: textColor
        )
        let tSize = attr.size()
        attr.draw(at: NSPoint(x: bounds.width - tSize.width - 9, y: (h - tSize.height) / 2))
    }
}

// MARK: - Quiet Progressive-Disclosure Info Icon (`ⓘ`)

final class LittyInfoButton: NSView {
    private let iconView = NSImageView()
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var customTint: LittyAccent?

    init(tooltip: String, accent: LittyAccent? = nil) {
        self.customTint = accent
        super.init(frame: NSRect(x: 0, y: 0, width: 15, height: 15))
        translatesAutoresizingMaskIntoConstraints = false
        self.toolTip = tooltip

        let cfg = NSImage.SymbolConfiguration(pointSize: 11, weight: .regular)
        iconView.image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: "Info")?
            .withSymbolConfiguration(cfg)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 15),
            heightAnchor.constraint(equalToConstant: 15),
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

// MARK: - Native macOS Menu Action Row

/// Full-width macOS native menu row with SF Symbol, title, and right-aligned SF Pro shortcut.
final class LittyMenuRowButton: NSView {
    private let onClick: () -> Void
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let trailingLabel = NSTextField(labelWithString: "")

    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var isPressed: Bool = false

    init(symbolName: String, title: String, trailing: String, onClick: @escaping () -> Void) {
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: title)?
            .withSymbolConfiguration(cfg)
        iconView.contentTintColor = .secondaryLabelColor
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 16),
            iconView.heightAnchor.constraint(equalToConstant: 16),
        ])

        titleLabel.stringValue = title
        titleLabel.font = LittyTheme.rowTitleFont
        titleLabel.textColor = .labelColor

        trailingLabel.stringValue = trailing
        trailingLabel.font = LittyTheme.shortcutFont
        trailingLabel.textColor = .tertiaryLabelColor
        trailingLabel.alignment = .right

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [iconView, titleLabel, spacer, trailingLabel])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 7
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 26),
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

    func setShortcutDimmed(_ dimmed: Bool) {
        trailingLabel.alphaValue = dimmed ? 0.35 : 1.0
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
                layer?.backgroundColor = LittyTheme.surfaceCardPressed(dark: dark).cgColor
            } else if isHovered {
                layer?.backgroundColor = LittyTheme.surfaceCardHover(dark: dark).cgColor
            } else {
                layer?.backgroundColor = NSColor.clear.cgColor
            }
            iconView.contentTintColor = isHovered ? .labelColor : .secondaryLabelColor
        }
    }
}

// MARK: - Adaptive Surface Card (Used in Settings & Grouped Panels)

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
                layer?.backgroundColor = c.withAlphaComponent(dark ? 0.11 : 0.08).cgColor
                layer?.borderColor = c.withAlphaComponent(dark ? 0.36 : 0.32).cgColor
            } else {
                layer?.backgroundColor = LittyTheme.surfaceCard(dark: dark).cgColor
                layer?.borderColor = LittyTheme.hairline(dark: dark).cgColor
            }
        }
    }
}

// MARK: - Tactile Action Pill Button (Instant mouseDown scale 0.965)

final class LittyTactileButton: NSView {
    enum Style {
        case compactPill(title: String)
        case accentPill(title: String, accent: LittyAccent)
        case plainText(title: String)
    }

    private let style: Style
    private let onClick: () -> Void
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var isPressed: Bool = false
    private let titleLabel = NSTextField(labelWithString: "")

    var titleText: String = "" {
        didSet { titleLabel.stringValue = titleText }
    }

    var isHighlightedState: Bool = false {
        didSet {
            if isHighlightedState != oldValue { updateColors() }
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

        case let .accentPill(title, _):
            layer?.cornerRadius = 5.5
            titleText = title
            titleLabel.stringValue = title
            titleLabel.font = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
            titleLabel.alignment = .center
            titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
            titleLabel.translatesAutoresizingMaskIntoConstraints = false
            addSubview(titleLabel)
            setContentCompressionResistancePriority(.required, for: .horizontal)
            NSLayoutConstraint.activate([
                heightAnchor.constraint(equalToConstant: 20),
                titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
                titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
                titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])

        case let .plainText(title):
            layer?.cornerRadius = 5
            layer?.borderWidth = 0
            titleText = title
            titleLabel.stringValue = title
            titleLabel.font = NSFont.systemFont(ofSize: 12, weight: .regular)
            titleLabel.textColor = .secondaryLabelColor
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
                    layer?.backgroundColor = LittyTheme.surfaceCardPressed(dark: dark).cgColor
                } else if isHovered {
                    layer?.backgroundColor = LittyTheme.surfaceControlHover(dark: dark).cgColor
                } else {
                    layer?.backgroundColor = LittyTheme.surfaceControl(dark: dark).cgColor
                }
                layer?.borderColor = (isHovered ? LittyTheme.hairlineStrong(dark: dark) : LittyTheme.hairline(dark: dark)).cgColor

            case let .accentPill(_, accent):
                let c = accent.color(dark: dark)
                if isHighlightedState {
                    layer?.backgroundColor = c.withAlphaComponent(dark ? 0.20 : 0.14).cgColor
                    layer?.borderColor = c.withAlphaComponent(0.42).cgColor
                    titleLabel.textColor = c
                } else {
                    layer?.backgroundColor = (isHovered ? LittyTheme.surfaceControlHover(dark: dark) : LittyTheme.surfaceControl(dark: dark)).cgColor
                    layer?.borderColor = LittyTheme.hairline(dark: dark).cgColor
                    titleLabel.textColor = isHovered ? .labelColor : .secondaryLabelColor
                }

            case .plainText:
                layer?.backgroundColor = (isHovered ? LittyTheme.surfaceCardHover(dark: dark) : NSColor.clear).cgColor
                titleLabel.textColor = isHovered ? .labelColor : .secondaryLabelColor
            }
        }
    }
}

// MARK: - Crisp Hairline Divider

final class LittyHairlineDivider: NSView {
    init() {
        super.init(frame: .zero)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 0.75).isActive = true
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
