import AppKit
import LittyCore
import QuartzCore

final class AnnotatorWindowController: NSWindowController, NSWindowDelegate {
    private let captured: CapturedImage
    private let canvasView: AnnotatorCanvasView
    private let onClosed: () -> Void

    private var toolButtons: [AnnotatorToolPill] = []
    private lazy var weightBar = AnnotatorWeightBar(labels: ["S", "M", "L", "XL"]) { [weak self] idx in
        self?.canvasView.applyStrengthPreset(index: idx)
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
    private var colorButtons: [ColorSwatchButton] = []
    private let toastView = AnnotatorToastPill()
    private var toastHideWorkItem: DispatchWorkItem?

    init(captured: CapturedImage, onClosed: @escaping () -> Void) {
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

        let toolbarHeight: CGFloat = 50
        let targetW = min(max(logicalW + 32, 870), screenVisible.width * 0.90)
        let targetH = min(max(logicalH + toolbarHeight + 32, 380), screenVisible.height * 0.88)

        let window = AnnotatorWindow(
            contentRect: NSRect(x: 0, y: 0, width: targetW, height: targetH),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Litty (\(captured.cgImage.width) × \(captured.cgImage.height))"
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(red: 0.071, green: 0.075, blue: 0.086, alpha: 1)
        window.minSize = NSSize(width: 830, height: 340)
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
        canvasView.onDocumentChanged = { [weak self] in
            self?.refreshToolbarState()
        }
        canvasView.onSelectionChanged = { [weak self] selected in
            self?.syncToolbarToSelection(selected)
        }
        canvasView.onToolChanged = { [weak self] tool in
            self?.highlightTool(tool)
        }
        canvasView.onCanvasSizeChanged = { [weak self] size in
            self?.window?.title = "Litty (\(Int(round(size.width))) × \(Int(round(size.height))))"
        }
        canvasView.onCropStateChanged = { [weak self] hasCrop in
            if hasCrop {
                self?.showToast("Return to crop, Esc to cancel")
            }
        }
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

    private func buildUI(in window: NSWindow) {
        let root = NSView(frame: window.contentLayoutRect)

        let toolbar = buildToolbar()
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        canvasView.translatesAutoresizingMaskIntoConstraints = false
        toastView.translatesAutoresizingMaskIntoConstraints = false

        let divider = LittyHairlineDivider()

        root.addSubview(toolbar)
        root.addSubview(divider)
        root.addSubview(canvasView)
        root.addSubview(toastView)

        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: root.topAnchor),
            toolbar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            toolbar.heightAnchor.constraint(equalToConstant: 48),

            divider.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: root.trailingAnchor),

            canvasView.topAnchor.constraint(equalTo: divider.bottomAnchor),
            canvasView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            canvasView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            canvasView.bottomAnchor.constraint(equalTo: root.bottomAnchor),

            toastView.centerXAnchor.constraint(equalTo: canvasView.centerXAnchor),
            toastView.bottomAnchor.constraint(equalTo: canvasView.bottomAnchor, constant: -16),
        ])

        window.contentView = root
    }

    private func buildToolbar() -> NSView {
        let container = NSVisualEffectView()
        container.material = .hudWindow
        container.blendingMode = .withinWindow
        container.state = .active

        let toolStack = NSStackView()
        toolStack.orientation = .horizontal
        toolStack.spacing = 4
        for tool in AnnotationTool.allCases {
            let btn = AnnotatorToolPill(tool: tool) { [weak self] picked in
                self?.selectTool(picked)
            }
            btn.isSelectedTool = (tool == canvasView.activeTool)
            toolButtons.append(btn)
            toolStack.addArrangedSubview(btn)
        }

        let swatchStack = NSStackView()
        swatchStack.orientation = .horizontal
        swatchStack.spacing = 4
        for (idx, color) in AnnotationColor.presets.enumerated() {
            let btn = ColorSwatchButton(color: color, tag: idx, target: self, action: #selector(colorPicked(_:)))
            btn.isSelectedSwatch = (color == canvasView.strokeStyle.color)
            colorButtons.append(btn)
            swatchStack.addArrangedSubview(btn)
        }

        weightBar.toolTip = "Stroke Weight / Text Size / Blur Strength ([ or ])"

        let copyPill = AnnotatorActionPill(title: "Copy", shortcut: "Esc", primary: false) { [weak self] in
            self?.handleCopyOnly()
        }
        copyPill.toolTip = "Copy to Clipboard (⌘C · Esc copies & closes)"

        let savePill = AnnotatorActionPill(title: "Save", shortcut: "⌘S", primary: true) { [weak self] in
            self?.handleSaveAndClose()
        }
        savePill.toolTip = "Save PNG & Close without copying (⌘S)"

        let vSep1 = makeVerticalDivider()
        let vSep2 = makeVerticalDivider()

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [
            toolStack,
            vSep1,
            swatchStack,
            weightBar,
            vSep2,
            undoButton,
            redoButton,
            deleteButton,
            spacer,
            copyPill,
            savePill,
        ])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        row.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
            row.centerYAnchor.constraint(equalTo: container.centerYAnchor),
        ])

        return container
    }

    private func makeVerticalDivider() -> NSView {
        let v = NSView()
        v.wantsLayer = true
        v.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.11).cgColor
        v.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            v.widthAnchor.constraint(equalToConstant: 1),
            v.heightAnchor.constraint(equalToConstant: 20),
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

        if event.keyCode == 53 && mods.isEmpty {
            copyAndClose()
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
        if tool == .text {
            weightBar.select(index: canvasView.textSizePresetIndex, notify: false)
        } else if tool == .blur {
            weightBar.select(index: canvasView.blurStrengthPresetIndex, notify: false)
        }
    }

    private func highlightTool(_ tool: AnnotationTool) {
        for btn in toolButtons {
            btn.isSelectedTool = (btn.tool == tool)
        }
    }

    private func stepWeight(_ delta: Int) {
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
            showToast("Copied Retina PNG")
        }
    }

    private func showToast(_ text: String) {
        toastHideWorkItem?.cancel()
        toastView.show(message: text)
        let work = DispatchWorkItem { [weak self] in
            self?.toastView.hide()
        }
        toastHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.35, execute: work)
    }

    private func handleSaveAndClose() {
        guard let flattened = canvasView.renderFlattenedImage() else { return }
        ClipboardExporter.savePNGWithPanel(
            flattened,
            scaleFactor: captured.scaleFactor,
            relativeTo: window
        ) { [weak self] url in
            if url != nil {
                self?.window?.close()
            }
        }
    }

    private func copyAndClose() {
        if let flattened = canvasView.renderFlattenedImage() {
            ClipboardExporter.copyPNGToPasteboard(flattened, scaleFactor: captured.scaleFactor)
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
        if let style = selected?.style {
            highlightColor(style.color)
            if let weightIdx = StrokeStyle.weightPresets.firstIndex(where: { abs($0 - style.lineWidth) < 0.25 }) {
                weightBar.select(index: weightIdx, notify: false)
            }
        } else if case let .blur(_, radius) = selected {
            weightBar.select(index: canvasView.blurPresetIndex(for: radius), notify: false)
        } else if case let .text(_, _, fontSize, color, _) = selected {
            highlightColor(color)
            weightBar.select(index: canvasView.fontSizePresetIndex(for: fontSize), notify: false)
        }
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
        stack.spacing = 3.5
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 40),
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
            let cell = WeightCell(title: title, width: title == "XL" ? 28 : 23) { [weak self] in
                self?.select(index: idx, notify: true)
            }
            cells.append(cell)
            stack.addArrangedSubview(cell)
        }

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 26),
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
        row.spacing = 6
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
            let alpha: CGFloat = isPressed ? 0.82 : (isHovered ? 0.90 : 1.0)
            layer?.backgroundColor = NSColor.white.withAlphaComponent(alpha).cgColor
        } else {
            let alpha: CGFloat = isPressed ? 0.18 : (isHovered ? 0.13 : 0.07)
            layer?.backgroundColor = NSColor.white.withAlphaComponent(alpha).cgColor
            layer?.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor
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
        super.init(frame: NSRect(x: 0, y: 0, width: 18, height: 18))
        self.tag = tag
        self.target = target
        self.action = action
        self.isBordered = false
        self.title = ""
        self.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 18),
            heightAnchor.constraint(equalToConstant: 18),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let circle = bounds.insetBy(dx: 2.5, dy: 2.5)
        ctx.setFillColor(swatchColor.cgColor)
        ctx.fillEllipse(in: circle)

        if isSelectedSwatch {
            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.setLineWidth(1.6)
            ctx.strokeEllipse(in: bounds.insetBy(dx: 1, dy: 1))
        } else {
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.28).cgColor)
            ctx.setLineWidth(0.75)
            ctx.strokeEllipse(in: circle)
        }
    }
}

private final class AnnotatorToastPill: NSView {
    private let visual = NSVisualEffectView()
    private let dot = NSView()
    private let label = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        alphaValue = 0
        isHidden = true

        visual.material = .hudWindow
        visual.blendingMode = .withinWindow
        visual.state = .active
        visual.wantsLayer = true
        visual.layer?.cornerRadius = 14
        visual.layer?.cornerCurve = .continuous
        visual.layer?.borderWidth = 0.75
        visual.layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        visual.translatesAutoresizingMaskIntoConstraints = false
        addSubview(visual)

        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3
        dot.layer?.backgroundColor = LittyAccent.nominal.color(dark: true).cgColor
        dot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: 6),
            dot.heightAnchor.constraint(equalToConstant: 6),
        ])

        label.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        label.textColor = NSColor.white.withAlphaComponent(0.95)

        let row = NSStackView(views: [dot, label])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        row.translatesAutoresizingMaskIntoConstraints = false
        visual.addSubview(row)

        NSLayoutConstraint.activate([
            visual.topAnchor.constraint(equalTo: topAnchor),
            visual.leadingAnchor.constraint(equalTo: leadingAnchor),
            visual.trailingAnchor.constraint(equalTo: trailingAnchor),
            visual.bottomAnchor.constraint(equalTo: bottomAnchor),
            visual.heightAnchor.constraint(equalToConstant: 28),
            row.leadingAnchor.constraint(equalTo: visual.leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: visual.trailingAnchor, constant: -12),
            row.centerYAnchor.constraint(equalTo: visual.centerYAnchor),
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
            return
        }
        alphaValue = 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = LittyTheme.easeOutCurve
            animator().alphaValue = 1
        }
    }

    func hide() {
        if LittyTheme.shouldReduceMotion {
            alphaValue = 0
            isHidden = true
            return
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.14
            ctx.timingFunction = LittyTheme.easeOutCurve
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                self?.isHidden = true
            }
        })
    }
}
