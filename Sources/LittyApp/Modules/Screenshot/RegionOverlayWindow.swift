import AppKit
import LittyCore

/// Interactive freeze-screen overlay for Area Screenshot and Text OCR selection.
final class RegionOverlayController {
    enum Mode {
        case areaSelection
        case ocrSelection
    }

    enum Result {
        case cropped(image: CapturedImage, screen: NSScreen)
        case cancelled
    }

    private var windows: [OverlayScreenWindow] = []
    private var completion: ((Result) -> Void)?
    private var localKeyMonitor: Any?
    private var globalKeyMonitor: Any?
    private var safetyTimer: Timer?

    func present(
        buffers: [FrozenScreenBuffer],
        mode: Mode,
        completion: @escaping (Result) -> Void
    ) {
        dismiss()
        self.completion = completion

        let cursorLocation = NSEvent.mouseLocation
        var keyWindow: OverlayScreenWindow?

        for buffer in buffers {
            let win = OverlayScreenWindow(
                buffer: buffer,
                mode: mode,
                onComplete: { [weak self] result in
                    self?.finish(with: result)
                }
            )
            win.orderFrontRegardless()
            if buffer.screen.frame.contains(cursorLocation) {
                keyWindow = win
            }
            windows.append(win)
        }

        // Install BOTH local and global Esc monitors so Escape ALWAYS cancels even if
        // macOS cooperative activation does not transfer focus to an .accessory overlay.
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.finish(with: .cancelled)
                return nil
            }
            return event
        }
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                Task { @MainActor in
                    self?.finish(with: .cancelled)
                }
            }
        }

        // Hard 60-second safety auto-dismiss so an overlay can NEVER stay stuck on screen.
        let timer = Timer(timeInterval: 60.0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.finish(with: .cancelled)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        safetyTimer = timer

        NSApplication.shared.activate()
        (keyWindow ?? windows.first)?.makeKeyAndOrderFront(nil)
        NSCursor.crosshair.push()
    }

    func dismiss() {
        safetyTimer?.invalidate()
        safetyTimer = nil

        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }

        guard !windows.isEmpty else { return }
        NSCursor.pop()
        for win in windows {
            win.orderOut(nil)
            win.close()
        }
        windows.removeAll()
        completion = nil
    }

    private func finish(with result: Result) {
        let cb = completion
        dismiss()
        cb?(result)
    }
}

private final class OverlayScreenWindow: NSWindow {
    private let overlayView: OverlaySelectionView

    init(
        buffer: FrozenScreenBuffer,
        mode: RegionOverlayController.Mode,
        onComplete: @escaping (RegionOverlayController.Result) -> Void
    ) {
        self.overlayView = OverlaySelectionView(
            buffer: buffer,
            mode: mode,
            onComplete: onComplete
        )

        super.init(
            contentRect: buffer.screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        setFrame(buffer.screen.frame, display: true)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = true
        hasShadow = false
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
        contentView = overlayView
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            overlayView.cancel()
        }
    }
}

private final class OverlaySelectionView: NSView {
    private let buffer: FrozenScreenBuffer
    private let mode: RegionOverlayController.Mode
    private let onComplete: (RegionOverlayController.Result) -> Void

    private var dragStart: CGPoint?
    private var dragCurrent: CGPoint?

    init(
        buffer: FrozenScreenBuffer,
        mode: RegionOverlayController.Mode,
        onComplete: @escaping (RegionOverlayController.Result) -> Void
    ) {
        self.buffer = buffer
        self.mode = mode
        self.onComplete = onComplete
        super.init(frame: NSRect(origin: .zero, size: buffer.screen.frame.size))
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var acceptsFirstResponder: Bool { true }

    func cancel() {
        onComplete(.cancelled)
    }

    override func rightMouseDown(with event: NSEvent) {
        cancel()
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        dragStart = pt
        dragCurrent = pt
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragStart != nil else { return }
        dragCurrent = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let start = dragStart else { return }
        let end = convert(event.locationInWindow, from: nil)
        let rect = AnnotationRenderer.normalizedRect(from: start, to: end)
        dragStart = nil
        dragCurrent = nil

        guard rect.width >= 4, rect.height >= 4 else {
            cancel()
            return
        }

        // Convert AppKit bottom-left points -> CGImage top-left Retina pixels.
        let scale = buffer.scaleFactor
        let cropRect = CGRect(
            x: (rect.minX * scale).rounded(),
            y: ((bounds.height - rect.maxY) * scale).rounded(),
            width: (rect.width * scale).rounded(),
            height: (rect.height * scale).rounded()
        ).intersection(CGRect(x: 0, y: 0, width: buffer.image.width, height: buffer.image.height))

        guard !cropRect.isNull, cropRect.width >= 2, cropRect.height >= 2,
              let cropped = buffer.image.cropping(to: cropRect)
        else {
            cancel()
            return
        }

        onComplete(.cropped(image: CapturedImage(cgImage: cropped, scaleFactor: scale), screen: buffer.screen))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        // 1. Draw the frozen Retina desktop image 1:1
        ctx.draw(buffer.image, in: bounds)

        // 2. Dim the whole screen slightly
        ctx.setFillColor(NSColor.black.withAlphaComponent(0.36).cgColor)
        ctx.fill(bounds)

        guard let start = dragStart, let current = dragCurrent else {
            let hint = (mode == .ocrSelection)
                ? "Drag over text to copy · Esc to cancel"
                : "Drag to select area · Esc to cancel"
            drawTopHint(hint, in: ctx)
            return
        }

        let selection = AnnotationRenderer.normalizedRect(from: start, to: current)
        guard selection.width > 1, selection.height > 1 else { return }

        // Re-draw crisp un-dimmed frozen image inside selection cutout
        ctx.saveGState()
        ctx.clip(to: selection)
        ctx.draw(buffer.image, in: bounds)
        ctx.restoreGState()

        // Crisp 1-pixel border (control blue tint for OCR, crisp white for Screenshot)
        let pixelWidth = 1.0 / max(1.0, buffer.scaleFactor)
        if mode == .ocrSelection {
            ctx.setStrokeColor(NSColor(red: 0.039, green: 0.518, blue: 1.0, alpha: 0.95).cgColor)
            ctx.setLineWidth(1.5)
            ctx.stroke(selection.insetBy(dx: 0.75, dy: 0.75))
            drawSizeBadge("OCR", near: selection)
        } else {
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.95).cgColor)
            ctx.setLineWidth(pixelWidth)
            ctx.stroke(selection.insetBy(dx: pixelWidth / 2.0, dy: pixelWidth / 2.0))
            let pxW = Int((selection.width * buffer.scaleFactor).rounded())
            let pxH = Int((selection.height * buffer.scaleFactor).rounded())
            drawSizeBadge("\(pxW) × \(pxH)", near: selection)
        }
    }

    private func drawSizeBadge(_ text: String, near rect: CGRect) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let textSize = str.size()
        let padX: CGFloat = 7
        let padY: CGFloat = 3
        let pillW = textSize.width + padX * 2
        let pillH = textSize.height + padY * 2

        let pillX = min(max(8, rect.minX), bounds.width - pillW - 8)
        let pillY = (rect.maxY + 8 + pillH < bounds.height) ? (rect.maxY + 8) : max(8, rect.minY - pillH - 8)
        let pillRect = CGRect(x: pillX, y: pillY, width: pillW, height: pillH)

        let path = NSBezierPath(roundedRect: pillRect, xRadius: 5, yRadius: 5)
        NSColor.black.withAlphaComponent(0.75).setFill()
        path.fill()
        str.draw(at: NSPoint(x: pillRect.minX + padX, y: pillRect.minY + padY))
    }

    private func drawTopHint(_ text: String, in ctx: CGContext) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.95),
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let size = str.size()
        let pillW = size.width + 24
        let pillH = size.height + 12
        let pillRect = CGRect(
            x: (bounds.width - pillW) / 2.0,
            y: bounds.height - pillH - 48,
            width: pillW,
            height: pillH
        )
        let path = NSBezierPath(roundedRect: pillRect, xRadius: pillH / 2.0, yRadius: pillH / 2.0)
        NSColor.black.withAlphaComponent(0.72).setFill()
        path.fill()
        str.draw(at: NSPoint(x: pillRect.minX + 12, y: pillRect.minY + 6))
    }
}
