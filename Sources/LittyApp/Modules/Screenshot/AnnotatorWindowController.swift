import AppKit
import LittyCore
import QuartzCore

final class AnnotatorWindowController: NSWindowController, NSWindowDelegate {
    private let captured: CapturedImage
    private let canvasView: AnnotatorCanvasView
    private let onClosed: () -> Void

    private var toolButtons: [AnnotatorToolPill] = []
    private let dimensionBadge = NSTextField(labelWithString: "")
    private lazy var weightBar = AnnotatorWeightBar(labels: ["S", "M", "L", "XL"]) { [weak self] idx in
        self?.canvasView.applyStrengthPreset(index: idx)
    }
    private lazy var redactModeBar = AnnotatorWeightBar(labels: ["Blur", "Solid"]) { [weak self] idx in
        guard let self else { return }
        let solid = (idx == 1)
        self.canvasView.applySolidRedactMode(solid)
        self.refreshContextCapsule()
    }
    private lazy var undoButton = AnnotatorIconPill(symbolName: "arrow.uturn.backward", tooltip: "Undo (⌘Z)") { [weak self] in
        self?.handleUndo()
    }
    private lazy var redoButton = AnnotatorIconPill(symbolName: "arrow.uturn.forward", tooltip: "Redo (⇧⌘Z)") { [weak self] in
        self?.handleRedo()
    }
    private lazy var deleteButton = AnnotatorIconPill(symbolName: "trash", tooltip: "Delete Selected (⌫)") { [weak self] in
        self?.handleDeleteSelected()
    }

    private let contextCapsule = NSVisualEffectView()
    private let swatchStack = NSStackView()
    private let contextSep = NSView()
    private var colorButtons: [ColorSwatchButton] = []

    private let toastView = AnnotatorToastPill()
    private var toastHideWorkItem: DispatchWorkItem?

    init(
        captured: CapturedImage,
        onClosed: @escaping () -> Void
    ) {
        self.captured = captured
        self.canvasView = AnnotatorCanvasView(captured: captured)
        self.onClosed = onClosed

        let mouse = NSEvent.mouseLocation
        let activeScreen = NSScreen.screens.first(where: { $0.frame.contains(mouse) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let screenVisible = activeScreen?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let logicalW = CGFloat(captured.cgImage.width) / max(1.0, captured.scaleFactor)
        let logicalH = CGFloat(captured.cgImage.height) / max(1.0, captured.scaleFactor)

        let toolbarHeight: CGFloat = 42
        let targetW = min(max(logicalW + 56, 700), screenVisible.width * 0.90)
        let targetH = min(max(logicalH + toolbarHeight + 84, 340), screenVisible.height * 0.86)

        let window = AnnotatorWindow(
            contentRect: NSRect(x: 0, y: 0, width: targetW, height: targetH),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = LittyChannel.currentMainBundle.displayName
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .visible
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(red: 0.063, green: 0.067, blue: 0.082, alpha: 1)
        window.minSize = NSSize(width: 690, height: 300)
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let origin = NSPoint(
            x: round(screenVisible.midX - targetW / 2),
            y: round(screenVisible.midY - targetH / 2)
        )
        window.setFrameOrigin(origin)
        window.isReleasedWhenClosed = false

        super.init(window: window)

        window.delegate = self
        window.onKeyShortcut = { [weak self] event in
            self?.handleKeyEvent(event) ?? false
        }

        buildUI(in: window)
        updateDimensionBadge(CGSize(width: captured.cgImage.width, height: captured.cgImage.height))

        canvasView.onDocumentChanged = { [weak self] in
            self?.refreshToolbarState()
        }
        canvasView.onSelectionChanged = { [weak self] selected in
            self?.syncToolbarToSelection(selected)
        }
        canvasView.onToolChanged = { [weak self] tool in
            self?.highlightTool(tool)
            self?.refreshContextCapsule()
        }
        canvasView.onCanvasSizeChanged = { [weak self] size in
            self?.updateDimensionBadge(size)
        }
        canvasView.onCropStateChanged = { [weak self] hasCrop in
            if hasCrop {
                self?.showToast("Return to crop, Esc to cancel")
            }
        }
        canvasView.onZoomChanged = { [weak self] zoom in
            let pct = Int((zoom * 100).rounded())
            if pct != 100 {
                self?.showToast("Zoom \(pct)% (⌘0 to reset)")
            }
        }
        highlightTool(canvasView.activeTool)
        refreshContextCapsule()
        refreshToolbarState()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func present() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func windowWillClose(_ notification: Notification) {
        canvasView.releaseCaches()
        onClosed()
    }

    private func updateDimensionBadge(_ size: CGSize) {
        dimensionBadge.stringValue = "\(Int(round(size.width))) × \(Int(round(size.height)))"
    }

    private func buildUI(in window: NSWindow) {
        let root = NSView(frame: window.contentLayoutRect)

        let toolbar = buildUnifiedToolbar()
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        canvasView.translatesAutoresizingMaskIntoConstraints = false
        toastView.translatesAutoresizingMaskIntoConstraints = false
        buildContextCapsule()

        let topDivider = LittyHairlineDivider()
        let divider = LittyHairlineDivider()

        root.addSubview(topDivider)
        root.addSubview(toolbar)
        root.addSubview(divider)
        root.addSubview(canvasView)
        root.addSubview(contextCapsule)
        root.addSubview(toastView)

        NSLayoutConstraint.activate([
            topDivider.topAnchor.constraint(equalTo: root.topAnchor),
            topDivider.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            topDivider.trailingAnchor.constraint(equalTo: root.trailingAnchor),

            toolbar.topAnchor.constraint(equalTo: topDivider.bottomAnchor),
            toolbar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            toolbar.heightAnchor.constraint(equalToConstant: 42),

            divider.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: root.trailingAnchor),

            canvasView.topAnchor.constraint(equalTo: divider.bottomAnchor),
            canvasView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            canvasView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            canvasView.bottomAnchor.constraint(equalTo: root.bottomAnchor),

            contextCapsule.centerXAnchor.constraint(equalTo: canvasView.centerXAnchor),
            contextCapsule.bottomAnchor.constraint(equalTo: canvasView.bottomAnchor, constant: -13),

            toastView.centerXAnchor.constraint(equalTo: canvasView.centerXAnchor),
            toastView.topAnchor.constraint(equalTo: canvasView.topAnchor, constant: 12),
        ])

        window.contentView = root
    }

    private func buildUnifiedToolbar() -> NSView {
        let container = NSVisualEffectView()
        container.material = .hudWindow
        container.blendingMode = .withinWindow
        container.state = .active

        dimensionBadge.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .medium)
        dimensionBadge.textColor = NSColor.white.withAlphaComponent(0.45)
        dimensionBadge.setContentCompressionResistancePriority(.required, for: .horizontal)

        let toolStack = NSStackView()
        toolStack.orientation = .horizontal
        toolStack.spacing = 3.5
        for tool in AnnotationTool.allCases {
            let btn = AnnotatorToolPill(tool: tool) { [weak self] picked in
                self?.selectTool(picked)
            }
            btn.isSelectedTool = (tool == canvasView.activeTool)
            toolButtons.append(btn)
            toolStack.addArrangedSubview(btn)
        }

        let savePill = AnnotatorActionPill(title: "Save", shortcut: "⌘S", primary: false) { [weak self] in
            self?.handleSaveAndClose()
        }
        savePill.toolTip = "Save PNG & Close without touching clipboard (⌘S)"

        let copyPill = AnnotatorActionPill(title: "Copy", shortcut: "↵", primary: true) { [weak self] in
            self?.copyAndClose()
        }
        copyPill.toolTip = "Copy Retina PNG and close (↵). ⌘C copies and stays open; Esc discards."

        let vSep1 = makeVerticalDivider()

        let flexSpacer = NSView()
        flexSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [
            toolStack,
            vSep1,
            undoButton,
            redoButton,
            deleteButton,
            flexSpacer,
            dimensionBadge,
            savePill,
            copyPill,
        ])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 5
        row.setCustomSpacing(10, after: dimensionBadge)
        row.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
            row.centerYAnchor.constraint(equalTo: container.centerYAnchor),
        ])

        return container
    }

    private func buildContextCapsule() {
        contextCapsule.material = .hudWindow
        contextCapsule.blendingMode = .withinWindow
        contextCapsule.state = .active
        contextCapsule.wantsLayer = true
        contextCapsule.layer?.cornerRadius = 18
        contextCapsule.layer?.cornerCurve = .continuous
        contextCapsule.layer?.borderWidth = 0.75
        contextCapsule.layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        contextCapsule.layer?.shadowColor = NSColor.black.cgColor
        contextCapsule.layer?.shadowOpacity = 0.48
        contextCapsule.layer?.shadowRadius = 14
        contextCapsule.layer?.shadowOffset = CGSize(width: 0, height: -4)
        contextCapsule.translatesAutoresizingMaskIntoConstraints = false

        swatchStack.orientation = .horizontal
        swatchStack.spacing = 5
        for (idx, color) in AnnotationColor.presets.enumerated() {
            let btn = ColorSwatchButton(color: color, tag: idx, target: self, action: #selector(colorPicked(_:)))
            btn.isSelectedSwatch = (color == canvasView.strokeStyle.color)
            colorButtons.append(btn)
            swatchStack.addArrangedSubview(btn)
        }

        contextSep.wantsLayer = true
        contextSep.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.14).cgColor
        contextSep.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            contextSep.widthAnchor.constraint(equalToConstant: 1),
            contextSep.heightAnchor.constraint(equalToConstant: 16),
        ])

        weightBar.toolTip = "Stroke Weight / Text Size / Blur Strength ([ or ])"
        redactModeBar.toolTip = "Gaussian Blur or Opaque Solid Redaction"

        let row = NSStackView(views: [swatchStack, redactModeBar, contextSep, weightBar])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        contextCapsule.addSubview(row)

        NSLayoutConstraint.activate([
            contextCapsule.heightAnchor.constraint(equalToConstant: 36),
            row.leadingAnchor.constraint(equalTo: contextCapsule.leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: contextCapsule.trailingAnchor, constant: -10),
            row.centerYAnchor.constraint(equalTo: contextCapsule.centerYAnchor),
        ])
    }

    private func refreshContextCapsule() {
        let selected = canvasView.selectedIndex.flatMap { idx in
            canvasView.document.items.indices.contains(idx) ? canvasView.document.items[idx] : nil
        }

        let effectiveTool = canvasView.activeTool
        let showBlurControls = (effectiveTool == .blur) || (effectiveTool == .select && selected?.isBlurOrRedact == true)
        let showStrokeOrTextControls =
            effectiveTool == .line || effectiveTool == .arrow || effectiveTool == .rectangle
            || effectiveTool == .freehand || effectiveTool == .text
            || (effectiveTool == .select && selected != nil && !(selected?.isBlurOrRedact ?? false))

        if showBlurControls {
            contextCapsule.isHidden = false
            swatchStack.isHidden = true
            redactModeBar.isHidden = false
            let isSolid = selected?.isRedact ?? canvasView.isSolidRedactMode
            redactModeBar.select(index: isSolid ? 1 : 0, notify: false)
            contextSep.isHidden = isSolid
            weightBar.isHidden = isSolid
            if !isSolid {
                if case let .blur(_, radius) = selected {
                    weightBar.select(index: canvasView.blurPresetIndex(for: radius), notify: false)
                } else {
                    weightBar.select(index: canvasView.blurStrengthPresetIndex, notify: false)
                }
            }
        } else if showStrokeOrTextControls {
            contextCapsule.isHidden = false
            swatchStack.isHidden = false
            redactModeBar.isHidden = true
            contextSep.isHidden = false
            weightBar.isHidden = false

            if effectiveTool == .text || selected?.isText == true {
                if case let .text(_, _, fontSize, color, _) = selected {
                    highlightColor(color)
                    weightBar.select(index: canvasView.fontSizePresetIndex(for: fontSize), notify: false)
                } else {
                    highlightColor(canvasView.strokeStyle.color)
                    weightBar.select(index: canvasView.textSizePresetIndex, notify: false)
                }
            } else {
                if let style = selected?.style {
                    highlightColor(style.color)
                    if let idx = StrokeStyle.weightPresets.firstIndex(where: { abs($0 - style.lineWidth) < 0.25 }) {
                        weightBar.select(index: idx, notify: false)
                    }
                } else {
                    highlightColor(canvasView.strokeStyle.color)
                    weightBar.select(index: canvasView.strokeWeightPresetIndex, notify: false)
                }
            }
        } else {
            contextCapsule.isHidden = true
        }
    }

    private func makeVerticalDivider() -> NSView {
        let v = NSView()
        v.wantsLayer = true
        v.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.11).cgColor
        v.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            v.widthAnchor.constraint(equalToConstant: 1),
            v.heightAnchor.constraint(equalToConstant: 18),
        ])
        return v
    }

    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])

        if canvasView.isEditingText {
            if event.keyCode == 53 && mods.isEmpty {
                canvasView.cancelInlineTextEdit()
                return true
            }
            if (event.keyCode == 36 || event.keyCode == 76) && mods.isEmpty {
                canvasView.commitInlineTextIfNeeded()
                return true
            }
            if mods == [.command] && event.charactersIgnoringModifiers?.lowercased() == "s" {
                handleSaveAndClose()
                return true
            }
            return false
        }

        if canvasView.hasPendingCrop {
            if (event.keyCode == 36 || event.keyCode == 76) && mods.isEmpty {
                if canvasView.commitPendingCrop() {
                    let sz = canvasView.activeImageSize
                    showToast("Cropped \(Int(round(sz.width))) × \(Int(round(sz.height)))")
                }
                return true
            }
            if event.keyCode == 53 && mods.isEmpty {
                canvasView.cancelPendingCrop()
                return true
            }
        }

        if (event.keyCode == 36 || event.keyCode == 76) && mods.isEmpty {
            copyAndClose()
            return true
        }

        if event.keyCode == 53 && mods.isEmpty {
            window?.close()
            return true
        }

        if (event.keyCode == 51 || event.keyCode == 117) && mods.isEmpty {
            if canvasView.selectedIndex != nil {
                canvasView.deleteSelection()
                return true
            }
            return false
        }

        guard let chars = event.charactersIgnoringModifiers?.lowercased() else {
            return false
        }

        if mods == [.command] {
            switch chars {
            case "c": handleCopyOnly(); return true
            case "s": handleSaveAndClose(); return true
            case "z": handleUndo(); return true
            case "y": handleRedo(); return true
            case "w": window?.close(); return true
            case "=", "+": canvasView.zoomLevel += 0.25; return true
            case "-": canvasView.zoomLevel -= 0.25; return true
            case "0": canvasView.zoomLevel = 1.0; return true
            default: return false
            }
        }

        if mods == [.command, .shift] && chars == "z" {
            handleRedo()
            return true
        }

        if mods.isEmpty {
            switch chars {
            case "v", "1": selectTool(.select); return true
            case "l", "2": selectTool(.line); return true
            case "a", "3": selectTool(.arrow); return true
            case "r", "4": selectTool(.rectangle); return true
            case "d", "5": selectTool(.freehand); return true
            case "b", "6": selectTool(.blur); return true
            case "t", "7": selectTool(.text); return true
            case "c", "8": selectTool(.crop); return true
            case "[": stepWeight(-1); return true
            case "]": stepWeight(+1); return true
            default: return false
            }
        }

        return false
    }

    private func selectTool(_ tool: AnnotationTool) {
        canvasView.prepareToolSwitch(to: tool)
        highlightTool(tool)
        refreshContextCapsule()
    }

    private func highlightTool(_ tool: AnnotationTool) {
        for btn in toolButtons {
            btn.isSelectedTool = (btn.tool == tool)
        }
    }

    private func stepWeight(_ delta: Int) {
        guard !contextCapsule.isHidden, !weightBar.isHidden else { return }
        let next = min(max(weightBar.selectedIndex + delta, 0), StrokeStyle.weightPresets.count - 1)
        weightBar.select(index: next, notify: true)
    }

    @objc private func colorPicked(_ sender: ColorSwatchButton) {
        guard sender.tag >= 0 && sender.tag < AnnotationColor.presets.count else { return }
        let selected = AnnotationColor.presets[sender.tag]
        canvasView.applyColor(selected)
        highlightColor(selected)
    }

    private func handleUndo() { canvasView.undo() }
    private func handleRedo() { canvasView.redo() }
    private func handleDeleteSelected() { canvasView.deleteSelection() }

    private func handleCopyOnly() {
        guard let flattened = canvasView.renderFlattenedImage() else { return }
        if ClipboardExporter.copyPNGToPasteboard(flattened, scaleFactor: captured.scaleFactor) {
            showToast("Copied Retina PNG (↵ to close)")
        }
    }

    private func showToast(_ text: String) {
        toastHideWorkItem?.cancel()
        toastView.show(message: text)
        let work = DispatchWorkItem { [weak self] in
            self?.toastView.hide()
        }
        toastHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.45, execute: work)
    }

    private func handleSaveAndClose() {
        guard let flattened = canvasView.renderFlattenedImage() else { return }
        ClipboardExporter.savePNGWithPanel(
            flattened,
            scaleFactor: captured.scaleFactor,
            relativeTo: window
        ) { [weak self] url in
            if url != nil {
                let targetScreen = self?.window?.screen
                self?.window?.close()
                LittyFloatingToast.shared.show(message: "Saved PNG", on: targetScreen)
            }
        }
    }

    private func copyAndClose() {
        let targetScreen = window?.screen
        if let flattened = canvasView.renderFlattenedImage() {
            if ClipboardExporter.copyPNGToPasteboard(flattened, scaleFactor: captured.scaleFactor) {
                LittyFloatingToast.shared.show(message: "Copied screenshot", on: targetScreen)
            }
        }
        window?.close()
    }

    private func refreshToolbarState() {
        undoButton.isEnabled = canvasView.document.canUndo
        redoButton.isEnabled = canvasView.document.canRedo
        deleteButton.isEnabled = canvasView.selectedIndex != nil
    }

    private func syncToolbarToSelection(_ selected: AnnotationItem?) {
        deleteButton.isEnabled = (selected != nil)
        refreshContextCapsule()
    }

    private func highlightColor(_ color: AnnotationColor) {
        for (idx, btn) in colorButtons.enumerated() {
            btn.isSelectedSwatch = (AnnotationColor.presets[idx] == color)
        }
    }
}

private final class AnnotatorWindow: NSWindow {
    var onKeyShortcut: ((NSEvent) -> Bool)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if onKeyShortcut?(event) == true { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if onKeyShortcut?(event) == true { return }
        super.keyDown(with: event)
    }
}

private func applyHUDPressTransform(on view: NSView, pressed: Bool) {
    guard !LittyTheme.shouldReduceMotion, let layer = view.layer else { return }
    let target: CGFloat = pressed ? 0.965 : 1.0
    let cx = view.bounds.midX
    let cy = view.bounds.midY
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
    layer.add(anim, forKey: "hudPress")
}

private final class AnnotatorToolPill: NSView {
    let tool: AnnotationTool
    private let onSelect: (AnnotationTool) -> Void
    private let iconView = NSImageView()
    private let keyLabel = NSTextField(labelWithString: "")
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var isPressed: Bool = false

    var isSelectedTool: Bool = false {
        didSet { updateStyle() }
    }

    init(tool: AnnotationTool, onSelect: @escaping (AnnotationTool) -> Void) {
        self.tool = tool
        self.onSelect = onSelect
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false
        self.toolTip = "\(tool.label) (\(tool.shortcutLetter) / \(tool.shortcutDigit))"

        let symbolName: String = switch tool {
        case .select: "cursorarrow"
        case .line: "line.diagonal"
        case .arrow: "arrow.up.right"
        case .rectangle: "rectangle"
        case .freehand: "pencil.tip"
        case .blur: "drop.halffull"
        case .text: "textformat"
        case .crop: "crop"
        }
        let cfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .medium)
        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: tool.label)?
            .withSymbolConfiguration(cfg)

        keyLabel.stringValue = tool.shortcutLetter
        keyLabel.font = NSFont.systemFont(ofSize: 9.5, weight: .semibold)

        let stack = NSStackView(views: [iconView, keyLabel])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 3
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 36),
            heightAnchor.constraint(equalToConstant: 26),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        updateStyle()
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

    override func mouseEntered(with event: NSEvent) { isHovered = true; updateStyle() }
    override func mouseExited(with event: NSEvent) {
        isHovered = false
        if isPressed {
            isPressed = false
            applyHUDPressTransform(on: self, pressed: false)
        }
        updateStyle()
    }
    override func mouseDown(with event: NSEvent) {
        isPressed = true
        applyHUDPressTransform(on: self, pressed: true)
        updateStyle()
    }
    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        isPressed = false
        applyHUDPressTransform(on: self, pressed: false)
        updateStyle()
        if inside { onSelect(tool) }
    }

    private func updateStyle() {
        if isSelectedTool {
            layer?.backgroundColor = NSColor.white.cgColor
            iconView.contentTintColor = .black
            keyLabel.textColor = NSColor.black.withAlphaComponent(0.60)
        } else {
            let alpha: CGFloat = isPressed ? 0.16 : (isHovered ? 0.12 : 0.06)
            layer?.backgroundColor = NSColor.white.withAlphaComponent(alpha).cgColor
            iconView.contentTintColor = NSColor.white.withAlphaComponent(0.90)
            keyLabel.textColor = NSColor.white.withAlphaComponent(0.42)
        }
    }
}

private final class AnnotatorWeightBar: NSView {
    private let onSelect: (Int) -> Void
    private var cells: [WeightCell] = []
    private(set) var selectedIndex: Int = 0

    init(labels: [String], onSelect: @escaping (Int) -> Void) {
        self.onSelect = onSelect
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = NSColor.white.withAlphaComponent(0.06).cgColor
        layer?.borderWidth = 0.75
        layer?.borderColor = NSColor.white.withAlphaComponent(0.10).cgColor
        translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        for (idx, title) in labels.enumerated() {
            let w: CGFloat = title.count > 2 ? 42 : (title == "XL" ? 28 : 23)
            let cell = WeightCell(title: title, width: w) { [weak self] in
                self?.select(index: idx, notify: true)
            }
            cells.append(cell)
            stack.addArrangedSubview(cell)
        }

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 24),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
        ])
        select(index: 0, notify: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func select(index: Int, notify: Bool) {
        guard cells.indices.contains(index) else { return }
        selectedIndex = index
        for (i, cell) in cells.enumerated() {
            cell.isSelectedCell = (i == index)
        }
        if notify { onSelect(index) }
    }
}

private final class WeightCell: NSView {
    private let onClick: () -> Void
    private let label = NSTextField(labelWithString: "")
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false

    var isSelectedCell: Bool = false {
        didSet { updateStyle() }
    }

    init(title: String, width: CGFloat, onClick: @escaping () -> Void) {
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 5
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        label.stringValue = title
        label.font = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: width),
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        updateStyle()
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

    override func mouseEntered(with event: NSEvent) { isHovered = true; updateStyle() }
    override func mouseExited(with event: NSEvent) { isHovered = false; updateStyle() }
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onClick()
        }
    }

    private func updateStyle() {
        if isSelectedCell {
            layer?.backgroundColor = NSColor.white.withAlphaComponent(0.22).cgColor
            label.textColor = .white
        } else {
            layer?.backgroundColor = isHovered ? NSColor.white.withAlphaComponent(0.08).cgColor : NSColor.clear.cgColor
            label.textColor = NSColor.white.withAlphaComponent(isHovered ? 0.90 : 0.55)
        }
    }
}

private final class AnnotatorIconPill: NSView {
    private let onClick: () -> Void
    private let iconView = NSImageView()
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var isPressed: Bool = false

    var isEnabled: Bool = true {
        didSet { updateStyle() }
    }

    init(symbolName: String, tooltip: String, onClick: @escaping () -> Void) {
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.75
        translatesAutoresizingMaskIntoConstraints = false
        self.toolTip = tooltip

        let cfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .medium)
        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: tooltip)?
            .withSymbolConfiguration(cfg)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 28),
            heightAnchor.constraint(equalToConstant: 26),
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        updateStyle()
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

    override func mouseEntered(with event: NSEvent) { isHovered = true; updateStyle() }
    override func mouseExited(with event: NSEvent) {
        isHovered = false
        if isPressed {
            isPressed = false
            applyHUDPressTransform(on: self, pressed: false)
        }
        updateStyle()
    }
    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        isPressed = true
        applyHUDPressTransform(on: self, pressed: true)
        updateStyle()
    }
    override func mouseUp(with event: NSEvent) {
        guard isEnabled else { return }
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        isPressed = false
        applyHUDPressTransform(on: self, pressed: false)
        updateStyle()
        if inside { onClick() }
    }

    private func updateStyle() {
        if !isEnabled {
            layer?.backgroundColor = NSColor.white.withAlphaComponent(0.03).cgColor
            layer?.borderColor = NSColor.white.withAlphaComponent(0.06).cgColor
            iconView.contentTintColor = NSColor.white.withAlphaComponent(0.24)
            return
        }
        let bgAlpha: CGFloat = isPressed ? 0.16 : (isHovered ? 0.12 : 0.06)
        layer?.backgroundColor = NSColor.white.withAlphaComponent(bgAlpha).cgColor
        layer?.borderColor = NSColor.white.withAlphaComponent(isHovered ? 0.16 : 0.10).cgColor
        iconView.contentTintColor = NSColor.white.withAlphaComponent(0.88)
    }
}

private final class AnnotatorActionPill: NSView {
    private let primary: Bool
    private let onClick: () -> Void
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private var isPressed: Bool = false

    init(title: String, shortcut: String, primary: Bool, onClick: @escaping () -> Void) {
        self.primary = primary
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        layer?.borderWidth = primary ? 0 : 0.75
        translatesAutoresizingMaskIntoConstraints = false

        let t = NSTextField(labelWithString: title)
        t.font = NSFont.systemFont(ofSize: 11.5, weight: primary ? .semibold : .medium)
        t.textColor = primary ? .black : NSColor.white.withAlphaComponent(0.95)

        let k = NSTextField(labelWithString: shortcut)
        k.font = NSFont.systemFont(ofSize: 10.5, weight: .regular)
        k.textColor = primary ? NSColor.black.withAlphaComponent(0.55) : NSColor.white.withAlphaComponent(0.48)

        let row = NSStackView(views: [t, k])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 5
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 26),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        updateStyle()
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

    override func mouseEntered(with event: NSEvent) { isHovered = true; updateStyle() }
    override func mouseExited(with event: NSEvent) {
        isHovered = false
        if isPressed {
            isPressed = false
            applyHUDPressTransform(on: self, pressed: false)
        }
        updateStyle()
    }
    override func mouseDown(with event: NSEvent) {
        isPressed = true
        applyHUDPressTransform(on: self, pressed: true)
        updateStyle()
    }
    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        isPressed = false
        applyHUDPressTransform(on: self, pressed: false)
        updateStyle()
        if inside { onClick() }
    }

    private func updateStyle() {
        if primary {
            let alpha: CGFloat = isPressed ? 0.80 : (isHovered ? 0.92 : 1.0)
            layer?.backgroundColor = NSColor.white.withAlphaComponent(alpha).cgColor
        } else {
            let alpha: CGFloat = isPressed ? 0.16 : (isHovered ? 0.12 : 0.06)
            layer?.backgroundColor = NSColor.white.withAlphaComponent(alpha).cgColor
            layer?.borderColor = NSColor.white.withAlphaComponent(isHovered ? 0.18 : 0.11).cgColor
        }
    }
}

private final class ColorSwatchButton: NSButton {
    private let swatchColor: AnnotationColor
    var isSelectedSwatch: Bool = false {
        didSet { needsDisplay = true }
    }

    init(color: AnnotationColor, tag: Int, target: AnyObject, action: Selector) {
        self.swatchColor = color
        super.init(frame: NSRect(x: 0, y: 0, width: 20, height: 20))
        self.tag = tag
        self.target = target
        self.action = action
        self.isBordered = false
        self.title = ""
        self.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 20),
            heightAnchor.constraint(equalToConstant: 20),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let dotRect = bounds.insetBy(dx: 3.5, dy: 3.5)
        ctx.setFillColor(swatchColor.cgColor)
        ctx.fillEllipse(in: dotRect)

        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.24).cgColor)
        ctx.setLineWidth(0.75)
        ctx.strokeEllipse(in: dotRect)

        if isSelectedSwatch {
            let ringRect = bounds.insetBy(dx: 1.25, dy: 1.25)
            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.setLineWidth(1.5)
            ctx.strokeEllipse(in: ringRect)
        }
    }
}

private final class AnnotatorToastPill: NSView {
    private let label = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 13
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = NSColor(white: 0.08, alpha: 0.88).cgColor
        layer?.borderWidth = 0.75
        layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        alphaValue = 0
        isHidden = true

        label.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        label.textColor = NSColor.white.withAlphaComponent(0.95)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 26),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func show(message: String) {
        label.stringValue = message
        isHidden = false
        if LittyTheme.shouldReduceMotion {
            alphaValue = 1
        } else {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                ctx.timingFunction = LittyTheme.easeOutCurve
                animator().alphaValue = 1
            }
        }
    }

    func hide() {
        if LittyTheme.shouldReduceMotion {
            alphaValue = 0
            isHidden = true
        } else {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.18
                ctx.timingFunction = LittyTheme.easeOutCurve
                animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    self?.isHidden = true
                }
            })
        }
    }
}
