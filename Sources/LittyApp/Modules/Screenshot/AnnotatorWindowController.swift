import AppKit
import LittyCore

/// Fast, lightweight floating screenshot editor window.
/// - `Esc`: Flattens at native Retina resolution -> copies crisp PNG to clipboard -> closes & frees memory.
/// - `Cmd+S`: Saves PNG to disk.
/// - `Cmd+C`: Copies crisp PNG without closing.
/// - `Cmd+Z` / `Cmd+Shift+Z`: Undo / Redo.
/// - `1` / `2` / `3` / `4`: Line / Arrow / Draw / Blur.
final class AnnotatorWindowController: NSWindowController, NSWindowDelegate {
    private let captured: CapturedImage
    private let canvasView: AnnotatorCanvasView
    private let onClosed: () -> Void

    private let toolControl = NSSegmentedControl()
    private let weightControl = NSSegmentedControl()
    private let undoButton = NSButton()
    private let redoButton = NSButton()
    private let statusBadge = NSTextField(labelWithString: "Esc: Copy & Close")
    private var colorButtons: [ColorSwatchButton] = []

    init(captured: CapturedImage, onClosed: @escaping () -> Void) {
        self.captured = captured
        self.canvasView = AnnotatorCanvasView(captured: captured)
        self.onClosed = onClosed

        let screenVisible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let logicalW = CGFloat(captured.cgImage.width) / max(1.0, captured.scaleFactor)
        let logicalH = CGFloat(captured.cgImage.height) / max(1.0, captured.scaleFactor)

        let toolbarHeight: CGFloat = 48
        let targetW = min(max(logicalW + 32, 620), screenVisible.width * 0.86)
        let targetH = min(max(logicalH + toolbarHeight + 32, 360), screenVisible.height * 0.86)

        let window = AnnotatorWindow(
            contentRect: NSRect(x: 0, y: 0, width: targetW, height: targetH),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Litty Screenshot (\(captured.cgImage.width) × \(captured.cgImage.height))"
        window.appearance = NSAppearance(named: .darkAqua)
        window.minSize = NSSize(width: 580, height: 320)
        window.center()
        window.isReleasedWhenClosed = false

        super.init(window: window)

        window.delegate = self
        window.onKeyShortcut = { [weak self] event in
            self?.handleKeyEvent(event) ?? false
        }

        buildUI(in: window)
        canvasView.onDocumentChanged = { [weak self] in
            self?.refreshUndoButtons()
        }
        refreshUndoButtons()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func present() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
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

        let divider = NSBox()
        divider.boxType = .separator
        divider.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(toolbar)
        root.addSubview(divider)
        root.addSubview(canvasView)

        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: root.topAnchor),
            toolbar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            toolbar.heightAnchor.constraint(equalToConstant: 44),

            divider.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: root.trailingAnchor),

            canvasView.topAnchor.constraint(equalTo: divider.bottomAnchor),
            canvasView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            canvasView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            canvasView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])

        window.contentView = root
    }

    private func buildToolbar() -> NSView {
        let container = NSVisualEffectView()
        container.material = .headerView
        container.blendingMode = .withinWindow
        container.state = .active

        // Tools: Line / Arrow / Draw / Blur
        let tools = AnnotationTool.allCases
        toolControl.segmentCount = tools.count
        toolControl.trackingMode = .selectOne
        toolControl.controlSize = .small
        for (idx, tool) in tools.enumerated() {
            toolControl.setLabel("\(tool.label)", forSegment: idx)
            toolControl.setWidth(52, forSegment: idx)
        }
        toolControl.selectedSegment = tools.firstIndex(of: canvasView.activeTool) ?? 1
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

        // Line weights: S / M / L / XL
        let weightLabels = ["S", "M", "L", "XL"]
        weightControl.segmentCount = weightLabels.count
        weightControl.trackingMode = .selectOne
        weightControl.controlSize = .small
        for (idx, label) in weightLabels.enumerated() {
            weightControl.setLabel(label, forSegment: idx)
            weightControl.setWidth(26, forSegment: idx)
        }
        weightControl.selectedSegment = 1
        weightControl.target = self
        weightControl.action = #selector(weightChanged)

        // Undo / Redo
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

        // Status / Actions
        statusBadge.font = .systemFont(ofSize: 11, weight: .regular)
        statusBadge.textColor = .secondaryLabelColor

        let copyBtn = NSButton(title: "Copy", target: self, action: #selector(handleCopyOnly))
        copyBtn.bezelStyle = .rounded
        copyBtn.controlSize = .small
        copyBtn.toolTip = "Copy to Clipboard (⌘C)"

        let saveBtn = NSButton(title: "Save", target: self, action: #selector(handleSave))
        saveBtn.bezelStyle = .rounded
        saveBtn.controlSize = .small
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
            spacer,
            statusBadge,
            copyBtn,
            saveBtn,
        ])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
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

        guard let chars = event.charactersIgnoringModifiers?.lowercased() else {
            return false
        }

        if mods == [.command] {
            switch chars {
            case "c":
                handleCopyOnly()
                return true
            case "s":
                handleSave()
                return true
            case "z":
                handleUndo()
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
            case "1": selectTool(.line); return true
            case "2": selectTool(.arrow); return true
            case "3": selectTool(.freehand); return true
            case "4": selectTool(.blur); return true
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
    }

    private func stepWeight(_ delta: Int) {
        let next = min(max(weightControl.selectedSegment + delta, 0), StrokeStyle.weightPresets.count - 1)
        weightControl.selectedSegment = next
        canvasView.strokeStyle.lineWidth = StrokeStyle.weightPresets[next]
    }

    @objc private func toolChanged() {
        let idx = toolControl.selectedSegment
        guard idx >= 0 && idx < AnnotationTool.allCases.count else { return }
        canvasView.activeTool = AnnotationTool.allCases[idx]
    }

    @objc private func colorPicked(_ sender: ColorSwatchButton) {
        guard sender.tag >= 0 && sender.tag < AnnotationColor.presets.count else { return }
        let selected = AnnotationColor.presets[sender.tag]
        canvasView.strokeStyle.color = selected
        for btn in colorButtons {
            btn.isSelectedSwatch = (btn.tag == sender.tag)
        }
    }

    @objc private func weightChanged() {
        let idx = weightControl.selectedSegment
        guard idx >= 0 && idx < StrokeStyle.weightPresets.count else { return }
        canvasView.strokeStyle.lineWidth = StrokeStyle.weightPresets[idx]
    }

    @objc private func handleUndo() {
        canvasView.undo()
    }

    @objc private func handleRedo() {
        canvasView.redo()
    }

    @objc private func handleCopyOnly() {
        guard let flattened = canvasView.renderFlattenedImage() else { return }
        if ClipboardExporter.copyPNGToPasteboard(flattened, scaleFactor: captured.scaleFactor) {
            statusBadge.stringValue = "Copied ✓"
            statusBadge.textColor = .systemGreen
        }
    }

    @objc private func handleSave() {
        guard let flattened = canvasView.renderFlattenedImage() else { return }
        ClipboardExporter.savePNGWithPanel(
            flattened,
            scaleFactor: captured.scaleFactor,
            relativeTo: window
        ) { [weak self] url in
            if url != nil {
                self?.statusBadge.stringValue = "Saved ✓"
                self?.statusBadge.textColor = .systemGreen
            }
        }
    }

    private func copyAndClose() {
        if let flattened = canvasView.renderFlattenedImage() {
            ClipboardExporter.copyPNGToPasteboard(flattened, scaleFactor: captured.scaleFactor)
        }
        window?.close()
    }

    private func refreshUndoButtons() {
        undoButton.isEnabled = canvasView.document.canUndo
        redoButton.isEnabled = canvasView.document.canRedo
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
