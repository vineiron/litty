import AppKit
import QuartzCore

// MARK: - Semantic Status Accent

/// Semantic color tokens used strictly to signal live active overrides, permissions, or warnings.
/// Idle chrome always stays calm monochrome.
enum LittyAccent: Equatable {
    case nominal  // Battery Charge Limit active · Permission granted
    case caution  // Lid-Closed Awake active · Needs approval · Warm thermal
    case control  // Manual Fan active · Selected tool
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

// MARK: - Central Design Tokens

enum LittyTheme {
    // Spacing & Geometry (4pt base grid)
    static let popoverWidth: CGFloat = 324
    static let outerPadding: CGFloat = 12
    static let cardPadding: CGFloat = 10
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
            return dark
                ? NSColor(white: 0.17, alpha: 1.0)
                : NSColor(white: 0.94, alpha: 1.0)
        }
        return dark
            ? NSColor(white: 1.0, alpha: 0.055)
            : NSColor(white: 0.0, alpha: 0.036)
    }

    static func surfaceCardHover(dark: Bool) -> NSColor {
        dark
            ? NSColor(white: 1.0, alpha: 0.095)
            : NSColor(white: 0.0, alpha: 0.068)
    }

    static func surfaceCardPressed(dark: Bool) -> NSColor {
        dark
            ? NSColor(white: 1.0, alpha: 0.135)
            : NSColor(white: 0.0, alpha: 0.098)
    }

    static func surfaceControl(dark: Bool) -> NSColor {
        dark
            ? NSColor(white: 1.0, alpha: 0.075)
            : NSColor(white: 1.0, alpha: 0.84)
    }

    static func surfaceControlHover(dark: Bool) -> NSColor {
        dark
            ? NSColor(white: 1.0, alpha: 0.125)
            : NSColor(white: 1.0, alpha: 0.96)
    }

    static func hairline(dark: Bool) -> NSColor {
        let boost: CGFloat = shouldIncreaseContrast ? 0.09 : 0.0
        return dark
            ? NSColor(white: 1.0, alpha: 0.09 + boost)
            : NSColor(white: 0.0, alpha: 0.08 + boost)
    }

    static func hairlineStrong(dark: Bool) -> NSColor {
        dark
            ? NSColor(white: 1.0, alpha: 0.17)
            : NSColor(white: 0.0, alpha: 0.14)
    }

    // Typography Helpers
    static let metricHeroFont = NSFont.monospacedDigitSystemFont(ofSize: 18, weight: .semibold)
    static let headerTitleFont = NSFont.systemFont(ofSize: 14, weight: .semibold)
    static let sectionFont = NSFont.systemFont(ofSize: 9.5, weight: .semibold)
    static let rowTitleFont = NSFont.systemFont(ofSize: 12, weight: .medium)
    static let rowSubFont = NSFont.systemFont(ofSize: 10.5, weight: .regular)
    static let monoValueFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
    static let keycapFont = NSFont.monospacedSystemFont(ofSize: 9.5, weight: .medium)
    static let microBadgeFont = NSFont.systemFont(ofSize: 9.5, weight: .semibold)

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
            // Track behind active Clean Mode fill
            let track = CGMutablePath()
            track.addArc(center: center, radius: radius, startAngle: startA, endAngle: endA, clockwise: false)
            ctx.addPath(track)
            ctx.setStrokeColor(color.copy(alpha: 0.22) ?? color)
            ctx.setLineWidth(strokeW)
            ctx.setLineCap(.butt)
            ctx.strokePath()

            let clamped = min(max(progress, 0), 1)
            if clamped > 0.002 {
                // Sweep along the 270-degree arc length clockwise from startA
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
}

// MARK: - Brand Mark View

final class LittyBrandMarkView: NSView {
    private let size: CGFloat

    init(size: CGFloat = 17) {
        self.size = size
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

// MARK: - Adaptive Surface Card

/// Rounded 10pt hairline-bordered surface container adapting automatically to Dark/Light mode
/// and optional semantic active override tinting.
final class LittyCardView: NSView {
    var statusAccent: LittyAccent? {
        didSet {
            if statusAccent != oldValue {
                updateAppearanceColors()
            }
        }
    }

    var cornerRadius: CGFloat {
        didSet {
            layer?.cornerRadius = cornerRadius
        }
    }

    init(cornerRadius: CGFloat = LittyTheme.cardRadius) {
        self.cornerRadius = cornerRadius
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

// MARK: - Top Telemetry Glance Tile

/// Compact 3-up metric tile (BATTERY / THERMAL / FANS) with tabular numerals so live updates never jitter.
final class LittyMetricTile: NSView {
    private let card = LittyCardView(cornerRadius: LittyTheme.cardRadius)
    private let headerLabel = NSTextField(labelWithString: "")
    private let dotView = NSView()
    private let valueLabel = NSTextField(labelWithString: "—")
    private let subLabel = NSTextField(labelWithString: "—")

    private var currentTitle: String = ""
    private var currentAccent: LittyAccent?

    init(title: String) {
        self.currentTitle = title
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setupUI()
        applyTitleAndAccent()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    private func setupUI() {
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: topAnchor),
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: 64),
        ])

        dotView.wantsLayer = true
        dotView.layer?.cornerRadius = 2.5
        dotView.translatesAutoresizingMaskIntoConstraints = false
        dotView.isHidden = true
        NSLayoutConstraint.activate([
            dotView.widthAnchor.constraint(equalToConstant: 5),
            dotView.heightAnchor.constraint(equalToConstant: 5),
        ])

        valueLabel.font = LittyTheme.metricHeroFont
        valueLabel.textColor = .labelColor
        valueLabel.lineBreakMode = .byTruncatingTail
        valueLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        subLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular)
        subLabel.textColor = .secondaryLabelColor
        subLabel.lineBreakMode = .byTruncatingTail
        subLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let topRow = NSStackView(views: [headerLabel, spacer, dotView])
        topRow.orientation = .horizontal
        topRow.alignment = .centerY

        let stack = NSStackView(views: [topRow, valueLabel, subLabel])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.setCustomSpacing(3, after: topRow)
        stack.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 7),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 9),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -9),
            topRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyTitleAndAccent()
    }

    func update(value: String, subtitle: String, accent: LittyAccent? = nil, tooltip: String? = nil) {
        valueLabel.stringValue = value
        subLabel.stringValue = subtitle
        toolTip = tooltip
        if currentAccent != accent {
            currentAccent = accent
            card.statusAccent = accent
            applyTitleAndAccent()
        }
    }

    private func applyTitleAndAccent() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        let titleColor = currentAccent?.color(dark: dark) ?? .tertiaryLabelColor
        headerLabel.attributedStringValue = LittyTheme.attributed(
            currentTitle,
            font: NSFont.systemFont(ofSize: 9, weight: .semibold),
            color: titleColor,
            tracking: 0.55
        )
        if let accent = currentAccent {
            dotView.isHidden = false
            dotView.layer?.backgroundColor = accent.color(dark: dark).cgColor
        } else {
            dotView.isHidden = true
        }
    }
}

// MARK: - Tactile Action Button (Instant mouseDown scale 0.97 + hover)

final class LittyTactileButton: NSView {
    enum Style {
        case captureTile(title: String, shortcut: String)
        case compactPill(title: String)
        case iconButton(symbolName: String, tooltip: String)
    }

    private let style: Style
    private let onClick: () -> Void
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var isPressed: Bool = false

    private let titleLabel = NSTextField(labelWithString: "")
    private let subLabel = NSTextField(labelWithString: "")
    private let iconView = NSImageView()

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
        case let .captureTile(title, shortcut):
            layer?.cornerRadius = LittyTheme.buttonRadius
            titleText = title
            titleLabel.stringValue = title
            titleLabel.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
            titleLabel.textColor = .labelColor
            titleLabel.alignment = .center

            subLabel.stringValue = shortcut
            subLabel.font = LittyTheme.keycapFont
            subLabel.textColor = .tertiaryLabelColor
            subLabel.alignment = .center

            let stack = NSStackView(views: [titleLabel, subLabel])
            stack.orientation = .vertical
            stack.alignment = .centerX
            stack.spacing = 1.5
            stack.translatesAutoresizingMaskIntoConstraints = false
            addSubview(stack)

            NSLayoutConstraint.activate([
                heightAnchor.constraint(equalToConstant: 38),
                stack.centerXAnchor.constraint(equalTo: centerXAnchor),
                stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])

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
                heightAnchor.constraint(equalToConstant: 23),
                titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
                titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
                titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])

        case let .iconButton(symbolName, tooltip):
            layer?.cornerRadius = LittyTheme.pillRadius
            self.toolTip = tooltip
            let cfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .medium)
            let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: tooltip)?
                .withSymbolConfiguration(cfg)
            iconView.image = img
            iconView.contentTintColor = .secondaryLabelColor
            iconView.translatesAutoresizingMaskIntoConstraints = false
            addSubview(iconView)

            NSLayoutConstraint.activate([
                widthAnchor.constraint(equalToConstant: 24),
                heightAnchor.constraint(equalToConstant: 22),
                iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
                iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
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
        let loc = convert(event.locationInWindow, from: nil)
        let inside = bounds.contains(loc)
        isPressed = false
        updateColors()
        animatePress(pressed: false)
        if inside {
            onClick()
        }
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
            case .iconButton:
                if isPressed {
                    layer?.backgroundColor = LittyTheme.surfaceCardPressed(dark: dark).cgColor
                } else if isHovered {
                    layer?.backgroundColor = LittyTheme.surfaceCardHover(dark: dark).cgColor
                } else {
                    layer?.backgroundColor = LittyTheme.surfaceCard(dark: dark).cgColor
                }
                layer?.borderColor = (isHovered ? LittyTheme.hairlineStrong(dark: dark) : NSColor.clear).cgColor
                iconView.contentTintColor = isHovered ? .labelColor : .secondaryLabelColor

            case .captureTile, .compactPill:
                if isPressed {
                    layer?.backgroundColor = LittyTheme.surfaceCardPressed(dark: dark).cgColor
                } else if isHovered {
                    layer?.backgroundColor = LittyTheme.surfaceControlHover(dark: dark).cgColor
                } else {
                    layer?.backgroundColor = LittyTheme.surfaceControl(dark: dark).cgColor
                }
                layer?.borderColor = (isHovered ? LittyTheme.hairlineStrong(dark: dark) : LittyTheme.hairline(dark: dark)).cgColor
            }
        }
    }
}

// MARK: - Keyboard Shortcut Keycap Pill

final class LittyKeycapView: NSView {
    private let label = NSTextField(labelWithString: "")

    init(_ text: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = LittyTheme.keycapRadius
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.75
        translatesAutoresizingMaskIntoConstraints = false

        label.stringValue = text
        label.font = LittyTheme.keycapFont
        label.textColor = .secondaryLabelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 18),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 5.5),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5.5),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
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
            layer?.backgroundColor = LittyTheme.surfaceControl(dark: dark).cgColor
            layer?.borderColor = LittyTheme.hairline(dark: dark).cgColor
        }
    }
}

// MARK: - Status Badge Pill

final class LittyStatusPill: NSView {
    private let dot = NSView()
    private let label = NSTextField(labelWithString: "")
    private var currentText: String = ""
    private var currentAccent: LittyAccent?

    init(text: String = "", accent: LittyAccent? = nil) {
        self.currentText = text
        self.currentAccent = accent
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.75
        translatesAutoresizingMaskIntoConstraints = false

        dot.wantsLayer = true
        dot.layer?.cornerRadius = 2.5
        dot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: 5),
            dot.heightAnchor.constraint(equalToConstant: 5),
        ])

        let stack = NSStackView(views: [dot, label])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 4.5
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 18),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6.5),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        applyStyle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func update(text: String, accent: LittyAccent?) {
        currentText = text
        currentAccent = accent
        applyStyle()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyStyle()
    }

    private func applyStyle() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if let accent = currentAccent {
                let c = accent.color(dark: dark)
                dot.isHidden = false
                dot.layer?.backgroundColor = c.cgColor
                layer?.backgroundColor = c.withAlphaComponent(dark ? 0.16 : 0.13).cgColor
                layer?.borderColor = c.withAlphaComponent(0.34).cgColor
                label.attributedStringValue = LittyTheme.attributed(
                    currentText,
                    font: LittyTheme.microBadgeFont,
                    color: c,
                    tracking: 0.35
                )
            } else {
                dot.isHidden = true
                layer?.backgroundColor = NSColor.clear.cgColor
                layer?.borderColor = NSColor.clear.cgColor
                label.attributedStringValue = LittyTheme.attributed(
                    currentText,
                    font: LittyTheme.microBadgeFont,
                    color: .tertiaryLabelColor,
                    tracking: 0.45
                )
            }
        }
    }
}

// MARK: - Section Header & Hairline

final class LittySectionHeader: NSView {
    private let leftLabel = NSTextField(labelWithString: "")
    private let rightLabel = NSTextField(labelWithString: "")

    init(title: String, trailing: String? = nil) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        leftLabel.attributedStringValue = LittyTheme.attributed(
            title,
            font: LittyTheme.sectionFont,
            color: .tertiaryLabelColor,
            tracking: 0.65
        )
        rightLabel.font = NSFont.systemFont(ofSize: 9.5, weight: .medium)
        rightLabel.textColor = .tertiaryLabelColor
        rightLabel.stringValue = trailing ?? ""
        rightLabel.isHidden = (trailing == nil)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [leftLabel, spacer, rightLabel])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func setTrailing(_ text: String?) {
        rightLabel.stringValue = text ?? ""
        rightLabel.isHidden = (text == nil || text?.isEmpty == true)
    }
}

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

// MARK: - Compact Permission Footer Dot

final class LittyPermissionDot: NSView {
    private let dot = NSView()
    private let label = NSTextField(labelWithString: "")
    private var state: PermissionState = .notGranted

    init(name: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        dot.wantsLayer = true
        dot.layer?.cornerRadius = 2.75
        dot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: 5.5),
            dot.heightAnchor.constraint(equalToConstant: 5.5),
        ])

        label.stringValue = name
        label.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        label.textColor = .tertiaryLabelColor

        let stack = NSStackView(views: [dot, label])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        applyColor()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func update(state: PermissionState) {
        self.state = state
        applyColor()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColor()
    }

    private func applyColor() {
        let dark = LittyTheme.isDark(effectiveAppearance)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let color: NSColor = switch state {
            case .granted: LittyAccent.nominal.color(dark: dark)
            case .requiresApproval: LittyAccent.caution.color(dark: dark)
            case .notGranted: NSColor.tertiaryLabelColor.withAlphaComponent(0.55)
            }
            dot.layer?.backgroundColor = color.cgColor
        }
    }
}
