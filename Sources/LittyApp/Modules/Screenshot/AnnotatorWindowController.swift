import AppKit
import LittyCore

/// Fast, lightweight floating screenshot editor window.
/// - `V/1` Select & Move (click shape to move, recolor, re-weight, or `Delete`!)
/// - `L/2` Line · `A/3` Arrow · `R/4` Rectangle · `D/5` Draw · `B/6` Blur
/// - `Esc`: Flattens at native Retina resolution -> copies crisp PNG to clipboard -> closes & frees memory.
/// - `Cmd+S` / Save: Saves crisp PNG to disk -> closes immediately WITHOUT touching clipboard.
/// - `Cmd+C`: Copies crisp PNG without closing.
/// - `Cmd+W`: Closes without saving or copying.
final class AnnotatorWindowController: NSWindowController, NSWindowDelegate {
    private let captured: CapturedImage
    private let canvasView: AnnotatorCanvasView
    private let onClosed: () -> Void

    private let toolControl = NSSegmentedControl()
    private let weightControl = NSSegmentedControl()
    private let undoButton = NSButton()
    private let redoButton = NSButton()
    private let deleteButton = NSButton()
    private let statusBadge = NSTextField(labelWithString: "Esc: Copy & Close")
    private var colorButtons: [ColorSwatchButton] = []
    private let toastView = AnnotatorToastPill()
    private var toastHideWorkItem: DispatchWorkItem?

    init(captured: CapturedImage, onClosed: @escaping () -> Void) {
        self.captured = captured
        self.canvasView = AnnotatorCanvasView(captured: captured)
        self.onClosed = onClosed

        let screenVisible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let logicalW = CGFloat(captured.cgImage.width) / max(1.0, captured.scaleFactor)
        let logicalH = CGFloat(captured.cgImage.height) / max(1.0, captured.scaleFactor)

        let toolbarHeight: CGFloat = 48
        let targetW = min(max(logicalW + 32, 820), screenVisible.width * 0.88)
        let targetH = min(max(logicalH + toolbarHeight + 32, 380), screenVisible.height * 0.88)

        let window = AnnotatorWindow(
            contentRect: NSRect(x: 0, y: 0, width: targetW, height: targetH),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Litty Screenshot (\(captured.cgImage.width) × \(captured.cgImage.height))"
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(red: 0.075, green: 0.078, blue: 0.088, alpha: 1)
        window.minSize = NSSize(width: 780, height: 340)
        window.center()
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
            guard let self, let idx = AnnotationTool.allCases.firstIndex(of: tool) else { return }
            self.toolControl.selectedSegment = idx
            self.updateHintForSelection()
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
        NSApplication.shared.activate()
    }

    func windowWillClose(_ notification: Notification) {
        canvasView.releaseCaches()
        onClosed()
    }

    // MARK: - Pure AppKit UI Construction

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
            toolbar.heightAnchor.constraint(equalToConstant: 46),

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

        // Tools with visible shortcut letters: Select (V), Line (L), Arrow (A), Rect (R), Draw (D), Blur (B)
        let tools = AnnotationTool.allCases
        toolControl.segmentCount = tools.count
        toolControl.trackingMode = .selectOne
        toolControl.controlSize = .small
        for (idx, tool) in tools.enumerated() {
            toolControl.setLabel(tool.toolbarTitle, forSegment: idx)
            toolControl.setToolTip("\(tool.label) (\(tool.shortcutLetter) or \(tool.shortcutDigit))", forSegment: idx)
        }
        toolControl.selectedSegment = tools.firstIndex(of: canvasView.activeTool) ?? 0
        toolControl.target = self
        toolControl.action = #selector(toolChanged)

        // Color swatches
        let swatchStack = NSStackView()
        swatchStack.orientation = .horizontal
        swatchStack.spacing = 4
        for (idx, color) in AnnotationColor.presets.enumerated() {
            let btn = ColorSwatchButton(color: color, tag: idx, target: self, action: #selector(colorPicked(_:)))
            btn.isSelectedSwatch = (color == canvasView.strokeStyle.color)
            colorButtons.append(btn)
            swatchStack.addArrangedSubview(btn)
        }

        // Line weights / Blur intensity: S / M / L / XL (defaults to S)
        let weightLabels = ["S", "M", "L", "XL"]
        let weightWidths: [CGFloat] = [26, 28, 26, 34]
        weightControl.segmentCount = weightLabels.count
        weightControl.trackingMode = .selectOne
        weightControl.controlSize = .small
        for (idx, label) in weightLabels.enumerated() {
            weightControl.setLabel(label, forSegment: idx)
            weightControl.setWidth(weightWidths[idx], forSegment: idx)
        }
        weightControl.toolTip = "Stroke Weight / Blur Strength ([ or ])"
        weightControl.selectedSegment = 0
        weightControl.target = self
        weightControl.action = #selector(weightChanged)

        // Undo / Redo / Delete Selection
        undoButton.image = NSImage(systemSymbolName: "arrow.uturn.backward", accessibilityDescription: "Undo")
        undoButton.bezelStyle = .rounded
        undoButton.controlSize = .small
        undoButton.toolTip = "Undo (⌘Z)"
        undoButton.target = self
        undoButton.action = #selector(handleUndo)

        redoButton.image = NSImage(systemSymbolName: "arrow.uturn.forward", accessibilityDescription: "Redo")
        redoButton.bezelStyle = .rounded
        redoButton.controlSize = .small
        redoButton.toolTip = "Redo (⇧⌘Z)"
        redoButton.target = self
        redoButton.action = #selector(handleRedo)

        deleteButton.image = NSImage(systemSymbolName: "trash", accessibilityDescription: "Delete Selected")
        deleteButton.bezelStyle = .rounded
        deleteButton.controlSize = .small
        deleteButton.toolTip = "Delete Selected Shape (⌫)"
        deleteButton.target = self
        deleteButton.action = #selector(handleDeleteSelected)

        // Status / Actions
        statusBadge.font = .systemFont(ofSize: 11, weight: .regular)
        statusBadge.textColor = .secondaryLabelColor

        let copyBtn = NSButton(title: "Copy", target: self, action: #selector(handleCopyOnly))
        copyBtn.bezelStyle = .rounded
        copyBtn.controlSize = .small
        copyBtn.toolTip = "Copy to Clipboard (⌘C)"

        let saveBtn = NSButton(title: "Save", target: self, action: #selector(handleSaveAndClose))
        saveBtn.bezelStyle = .rounded
        saveBtn.controlSize = .small
        saveBtn.toolTip = "Save PNG & Close without copying (⌘S)"
        saveBtn.keyEquivalent = "s"
        saveBtn.keyEquivalentModifierMask = [.command]

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [
            toolControl,
            swatchStack,
            weightControl,
            undoButton,
            redoButton,
            deleteButton,
            spacer,
            statusBadge,
            copyBtn,
            saveBtn,
        ])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        row.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -10),
            row.centerYAnchor.constraint(equalTo: container.centerYAnchor),
        ])

        return container
    }

    // MARK: - Keyboard Shortcuts

    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])

        // Esc -> Auto-copy crisp Retina PNG to clipboard & close editor!
        if event.keyCode == 53 && mods.isEmpty {
            copyAndClose()
            return true
        }

        // Backspace (51) or Forward Delete (117) -> Delete selected annotation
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
            case "c":
                handleCopyOnly()
                return true
            case "s":
                handleSaveAndClose()
                return true
            case "z":
                handleUndo()
                return true
            case "y":
                handleRedo()
                return true
            case "w":
                window?.close()
                return true
            default:
                return false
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
            case "[": stepWeight(-1); return true
            case "]": stepWeight(+1); return true
            default: return false
            }
        }

        return false
    }

    // MARK: - Actions

    private func selectTool(_ tool: AnnotationTool) {
        canvasView.activeTool = tool
        if let idx = AnnotationTool.allCases.firstIndex(of: tool) {
            toolControl.selectedSegment = idx
        }
        updateHintForSelection()
    }

    private func stepWeight(_ delta: Int) {
        let next = min(max(weightControl.selectedSegment + delta, 0), StrokeStyle.weightPresets.count - 1)
        weightControl.selectedSegment = next
        canvasView.applyStrengthPreset(index: next)
    }

    @objc private func toolChanged() {
        let idx = toolControl.selectedSegment
        guard idx >= 0 && idx < AnnotationTool.allCases.count else { return }
        canvasView.activeTool = AnnotationTool.allCases[idx]
        updateHintForSelection()
    }

    @objc private func colorPicked(_ sender: ColorSwatchButton) {
        guard sender.tag >= 0 && sender.tag < AnnotationColor.presets.count else { return }
        let selected = AnnotationColor.presets[sender.tag]
        canvasView.applyColor(selected)
        highlightColor(selected)
    }

    @objc private func weightChanged() {
        let idx = weightControl.selectedSegment
        guard idx >= 0 && idx < StrokeStyle.weightPresets.count else { return }
        canvasView.applyStrengthPreset(index: idx)
    }

    @objc private func handleUndo() {
        canvasView.undo()
    }

    @objc private func handleRedo() {
        canvasView.redo()
    }

    @objc private func handleDeleteSelected() {
        canvasView.deleteSelection()
    }

    @objc private func handleCopyOnly() {
        guard let flattened = canvasView.renderFlattenedImage() else { return }
        if ClipboardExporter.copyPNGToPasteboard(flattened, scaleFactor: captured.scaleFactor) {
            statusBadge.stringValue = "Copied ✓"
            statusBadge.textColor = LittyAccent.nominal.color(dark: true)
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

    /// Saves crisp Retina PNG to disk and closes immediately WITHOUT touching the clipboard.
    @objc private func handleSaveAndClose() {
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
        updateHintForSelection()
    }

    private func syncToolbarToSelection(_ selected: AnnotationItem?) {
        deleteButton.isEnabled = (selected != nil)
        if let style = selected?.style {
            highlightColor(style.color)
            if let weightIdx = StrokeStyle.weightPresets.firstIndex(where: { abs($0 - style.lineWidth) < 0.25 }) {
                weightControl.selectedSegment = weightIdx
            }
        } else if case let .blur(_, radius) = selected {
            weightControl.selectedSegment = canvasView.blurPresetIndex(for: radius)
        }
        updateHintForSelection()
    }

    private func highlightColor(_ color: AnnotationColor) {
        for (idx, btn) in colorButtons.enumerated() {
            btn.isSelectedSwatch = (AnnotationColor.presets[idx] == color)
        }
    }

    private func updateHintForSelection() {
        if canvasView.selectedIndex != nil {
            statusBadge.stringValue = "Drag: move · Handles: resize · ⌫ Del"
            statusBadge.textColor = .secondaryLabelColor
        } else {
            statusBadge.stringValue = "Esc: Copy & Close · ⌘S: Save & Close"
            statusBadge.textColor = .secondaryLabelColor
        }
    }
}

private final class AnnotatorWindow: NSWindow {
    var onKeyShortcut: ((NSEvent) -> Bool)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if onKeyShortcut?(event) == true {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if onKeyShortcut?(event) == true {
            return
        }
        super.keyDown(with: event)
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

/// Restrained frosted HUD micro-toast for instant copy feedback inside the Annotator canvas.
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
