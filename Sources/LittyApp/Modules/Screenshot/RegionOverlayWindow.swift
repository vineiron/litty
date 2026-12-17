import AppKit
import LittyCore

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
    private var cursorPushed: Bool = false

    func present(
        buffers: [FrozenScreenBuffer],
        mode: Mode,
        completion: @escaping (Result) -> Void
    ) {
        dismiss()
        guard !buffers.isEmpty else {
            completion(.cancelled)
            return
        }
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

        let timer = Timer(timeInterval: 60.0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.finish(with: .cancelled)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        safetyTimer = timer

        NSApplication.shared.activate()
        (keyWindow ?? windows.first)?.makeKeyAndOrderFront(nil)
        if !cursorPushed {
            NSCursor.crosshair.push()
            cursorPushed = true
        }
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

        if cursorPushed {
            NSCursor.pop()
            cursorPushed = false
        }

        guard !windows.isEmpty else {
            completion = nil
            return
        }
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

        let scale = buffer.scaleFactor
        let scaleX = CGFloat(buffer.image.width) / max(1.0, bounds.width)
        let scaleY = CGFloat(buffer.image.height) / max(1.0, bounds.height)
        let cropRect = CGRect(
            x: (rect.minX * scaleX).rounded(),
            y: ((bounds.height - rect.maxY) * scaleY).rounded(),
            width: (rect.width * scaleX).rounded(),
            height: (rect.height * scaleY).rounded()
        ).intersection(CGRect(x: 0, y: 0, width: buffer.image.width, height: buffer.image.height))

        guard !cropRect.isNull, cropRect.width >= 2, cropRect.height >= 2,
              let cropped = buffer.image.cropping(to: cropRect)
        else {
            cancel()
            return
        }

        onComplete(.cropped(
            image: CapturedImage(cgImage: cropped, scaleFactor: scale),
            screen: buffer.screen
        ))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        ctx.draw(buffer.image, in: bounds)

        ctx.setFillColor(NSColor.black.withAlphaComponent(0.38).cgColor)
        ctx.fill(bounds)

        guard let start = dragStart, let current = dragCurrent else {
            let hint: String = switch mode {
            case .ocrSelection:
                "Drag over text to extract (Esc to cancel)"
            case .areaSelection:
                "Drag to capture (Esc to cancel)"
            }
            drawTopHint(hint, in: ctx)
            return
        }

        let selection = AnnotationRenderer.normalizedRect(from: start, to: current)
        guard selection.width > 1, selection.height > 1 else { return }

        ctx.saveGState()
        ctx.clip(to: selection)
        ctx.draw(buffer.image, in: bounds)
        ctx.restoreGState()

        let strokeColor: NSColor = (mode == .ocrSelection)
            ? NSColor(red: 0.039, green: 0.518, blue: 1.0, alpha: 0.95)
            : NSColor.white.withAlphaComponent(0.65)
        let bracketColor: NSColor = (mode == .ocrSelection)
            ? NSColor(red: 0.25, green: 0.65, blue: 1.0, alpha: 1.0)
            : NSColor.white

        let pixelWidth = 1.0 / max(1.0, buffer.scaleFactor)
        ctx.setStrokeColor(strokeColor.cgColor)
        ctx.setLineWidth(pixelWidth)
        ctx.stroke(selection.insetBy(dx: pixelWidth / 2.0, dy: pixelWidth / 2.0))

        let arm = min(13.0, min(selection.width, selection.height) * 0.35)
        if arm >= 4.0 {
            ctx.saveGState()
            ctx.setStrokeColor(bracketColor.cgColor)
            ctx.setLineWidth(2.0)
            ctx.setLineCap(.square)
            let corners: [(CGPoint, CGFloat, CGFloat)] = [
                (CGPoint(x: selection.minX, y: selection.minY), 1, 1),
                (CGPoint(x: selection.maxX, y: selection.minY), -1, 1),
                (CGPoint(x: selection.minX, y: selection.maxY), 1, -1),
                (CGPoint(x: selection.maxX, y: selection.maxY), -1, -1),
            ]
            for (pt, dx, dy) in corners {
                ctx.move(to: CGPoint(x: pt.x + dx * arm, y: pt.y))
                ctx.addLine(to: pt)
                ctx.addLine(to: CGPoint(x: pt.x, y: pt.y + dy * arm))
                ctx.strokePath()
            }
            ctx.restoreGState()
        }

        if mode == .ocrSelection {
            drawSizeBadge("Extract Text", near: selection, in: ctx)
        } else {
            let pxW = Int((selection.width * buffer.scaleFactor).rounded())
            let pxH = Int((selection.height * buffer.scaleFactor).rounded())
            drawSizeBadge("\(pxW) × \(pxH)", near: selection, in: ctx)
        }
    }

    private func drawSizeBadge(_ text: String, near rect: CGRect, in ctx: CGContext) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.96),
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let textSize = str.size()
        let padX: CGFloat = 9
        let padY: CGFloat = 3.5
        let pillW = ceil(textSize.width) + padX * 2
        let pillH = ceil(textSize.height) + padY * 2

        let pillX = min(max(8, rect.minX), bounds.width - pillW - 8)
        let pillY = (rect.minY - pillH - 8 >= 8) ? (rect.minY - pillH - 8) : min(bounds.height - pillH - 8, rect.maxY + 8)
        let pillRect = CGRect(x: round(pillX), y: round(pillY), width: pillW, height: pillH)

        let path = CGPath(roundedRect: pillRect, cornerWidth: pillH / 2, cornerHeight: pillH / 2, transform: nil)
        ctx.saveGState()
        ctx.addPath(path)
        ctx.setFillColor(NSColor(white: 0.08, alpha: 0.86).cgColor)
        ctx.fillPath()
        ctx.addPath(path)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
        ctx.setLineWidth(0.75)
        ctx.strokePath()
        ctx.restoreGState()

        str.draw(at: NSPoint(x: pillRect.minX + padX, y: pillRect.minY + padY))
    }

    private func drawTopHint(_ text: String, in ctx: CGContext) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.95),
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let size = str.size()
        let pillW = ceil(size.width) + 26
        let pillH = ceil(size.height) + 12
        let pillRect = CGRect(
            x: round((bounds.width - pillW) / 2.0),
            y: round(bounds.height - pillH - 48),
            width: pillW,
            height: pillH
        )
        let path = CGPath(roundedRect: pillRect, cornerWidth: pillH / 2.0, cornerHeight: pillH / 2.0, transform: nil)
        ctx.saveGState()
        ctx.addPath(path)
        ctx.setFillColor(NSColor(white: 0.08, alpha: 0.84).cgColor)
        ctx.fillPath()
        ctx.addPath(path)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.16).cgColor)
        ctx.setLineWidth(0.75)
        ctx.strokePath()
        ctx.restoreGState()

        str.draw(at: NSPoint(x: pillRect.minX + 13, y: pillRect.minY + 6))
    }
}
