import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import LittyCore
import Metal

/// Two-layer AppKit + Metal-backed Core Image annotation canvas:
/// - Layer 1 (cached GPU raster): base screenshot + Gaussian blur regions (recomputed ONLY when blur changes).
/// - Layer 2 (live CoreGraphics vectors): Line, Arrow, Rectangle, Freehand + selection bounding box.
final class AnnotatorCanvasView: NSView {
    private let baseImage: CGImage
    private let baseCIImage: CIImage
    private let scaleFactor: CGFloat
    private let ciContext: CIContext

    private var cachedRasterWithBlurs: CGImage
    private var lastBakedBlurs: [(rect: CGRect, radius: CGFloat)] = []

    private(set) var document = AnnotationDocument()
    private(set) var selectedIndex: Int?
    var activeTool: AnnotationTool = .select
    var strokeStyle = StrokeStyle(color: .red, lineWidth: StrokeStyle.weightPresets[0])
    var blurStrengthPresetIndex: Int = 0
    var onDocumentChanged: (() -> Void)?
    var onSelectionChanged: ((AnnotationItem?) -> Void)?
    var onToolChanged: ((AnnotationTool) -> Void)?

    // Live in-progress drawing state (image pixel coordinates)
    private var draftStart: CGPoint?
    private var draftCurrent: CGPoint?
    private var draftFreehandPoints: [CGPoint] = []

    // Live in-progress move / resize state for Select tool
    private var dragBeforeSnapshot: [AnnotationItem]?
    private var dragOriginalItem: AnnotationItem?
    private var dragAnchor: CGPoint?
    private var activeResizeHandle: AnnotationItem.Handle?
    private var isDraggingBlur: Bool = false

    init(captured: CapturedImage) {
        self.baseImage = captured.cgImage
        self.baseCIImage = CIImage(cgImage: captured.cgImage)
        self.scaleFactor = max(1.0, captured.scaleFactor)

        if let device = MTLCreateSystemDefaultDevice() {
            self.ciContext = CIContext(mtlDevice: device, options: [.cacheIntermediates: false])
        } else {
            self.ciContext = CIContext(options: [.cacheIntermediates: false])
        }
        self.cachedRasterWithBlurs = captured.cgImage

        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isOpaque: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    // MARK: - Editing Operations

    func applyColor(_ color: AnnotationColor) {
        strokeStyle.color = color
        if let idx = selectedIndex, document.items.indices.contains(idx) {
            let updated = document.items[idx].withColor(color)
            if updated != document.items[idx] {
                document.replace(at: idx, with: updated)
                needsDisplay = true
                onDocumentChanged?()
            }
        }
    }

    func applyStrengthPreset(index: Int) {
        let clamped = min(max(index, 0), StrokeStyle.weightPresets.count - 1)
        let width = StrokeStyle.weightPresets[clamped]
        let blurPixels = StrokeStyle.blurRadiusPresets[clamped] * scaleFactor

        strokeStyle.lineWidth = width
        blurStrengthPresetIndex = clamped

        if let idx = selectedIndex, document.items.indices.contains(idx) {
            let current = document.items[idx]
            let updated: AnnotationItem = current.isBlur
                ? current.withBlurRadius(blurPixels)
                : current.withLineWidth(width)
            if updated != current {
                document.replace(at: idx, with: updated)
                if updated.isBlur {
                    rebakeBlurCacheIfNeeded()
                }
                needsDisplay = true
                onDocumentChanged?()
            }
        }
    }

    func blurPresetIndex(for blurRadiusPixels: CGFloat) -> Int {
        let logicalRadius = blurRadiusPixels / scaleFactor
        var bestIdx = 0
        var bestDist = CGFloat.greatestFiniteMagnitude
        for (idx, preset) in StrokeStyle.blurRadiusPresets.enumerated() {
            let dist = abs(preset - logicalRadius)
            if dist < bestDist {
                bestDist = dist
                bestIdx = idx
            }
        }
        return bestIdx
    }

    func deleteSelection() {
        guard let idx = selectedIndex, document.items.indices.contains(idx) else { return }
        document.remove(at: idx)
        selectedIndex = nil
        rebakeBlurCacheIfNeeded()
        needsDisplay = true
        onSelectionChanged?(nil)
        onDocumentChanged?()
    }

    func undo() {
        guard document.undo() else { return }
        clampSelection()
        rebakeBlurCacheIfNeeded()
        needsDisplay = true
        onSelectionChanged?(selectedItem)
        onDocumentChanged?()
    }

    func redo() {
        guard document.redo() else { return }
        clampSelection()
        rebakeBlurCacheIfNeeded()
        needsDisplay = true
        onSelectionChanged?(selectedItem)
        onDocumentChanged?()
    }

    func releaseCaches() {
        ciContext.clearCaches()
    }

    private var selectedItem: AnnotationItem? {
        guard let idx = selectedIndex, document.items.indices.contains(idx) else { return nil }
        return document.items[idx]
    }

    private func clampSelection() {
        if let idx = selectedIndex, !document.items.indices.contains(idx) {
            selectedIndex = nil
        }
    }

    /// Flattens base image + GPU blurs + all vector annotations at native Retina pixel resolution.
    func renderFlattenedImage() -> CGImage? {
        rebakeBlurCacheIfNeeded()

        let width = baseImage.width
        let height = baseImage.height
        let colorSpace = baseImage.colorSpace ?? CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return cachedRasterWithBlurs
        }

        ctx.interpolationQuality = .high
        ctx.draw(cachedRasterWithBlurs, in: CGRect(x: 0, y: 0, width: width, height: height))
        AnnotationRenderer.drawVectorItems(document.items, in: ctx, scaleMultiplier: scaleFactor)
        return ctx.makeImage()
    }

    // MARK: - Coordinate Mapping (View Points <-> Native Image Pixels)

    private var imageDisplayRect: CGRect {
        let padding: CGFloat = 12
        let avail = bounds.insetBy(dx: padding, dy: padding)
        guard avail.width > 1, avail.height > 1 else { return bounds }

        let imgW = CGFloat(baseImage.width)
        let imgH = CGFloat(baseImage.height)
        let scale = min(avail.width / imgW, avail.height / imgH)
        let drawW = imgW * scale
        let drawH = imgH * scale

        return CGRect(
            x: avail.midX - drawW / 2.0,
            y: avail.midY - drawH / 2.0,
            width: drawW,
            height: drawH
        )
    }

    private func viewPointToImagePixel(_ pt: CGPoint) -> CGPoint {
        let display = imageDisplayRect
        guard display.width > 0, display.height > 0 else { return .zero }

        let normX = min(max((pt.x - display.minX) / display.width, 0), 1)
        let normY = min(max((pt.y - display.minY) / display.height, 0), 1)
        return CGPoint(
            x: normX * CGFloat(baseImage.width),
            y: normY * CGFloat(baseImage.height)
        )
    }

    /// Converts ~10pt visual hit radius into image pixel coordinates.
    private var hitToleranceInImagePixels: CGFloat {
        let display = imageDisplayRect
        guard display.width > 0 else { return 14.0 }
        let pixelsPerPoint = CGFloat(baseImage.width) / display.width
        return max(12.0, 10.0 * pixelsPerPoint)
    }

    // MARK: - Mouse Drawing & Selection

    override func mouseDown(with event: NSEvent) {
        let viewPt = convert(event.locationInWindow, from: nil)
        let imgPt = viewPointToImagePixel(viewPt)

        // Allow grabbing handles of the currently selected shape in ANY tool (e.g. right after drawing!)
        if let idx = selectedIndex, document.items.indices.contains(idx),
           let handle = document.items[idx].hitTestHandle(imgPt, tolerance: hitToleranceInImagePixels * 1.2)
        {
            dragBeforeSnapshot = document.items
            dragOriginalItem = document.items[idx]
            dragAnchor = imgPt
            activeResizeHandle = handle
            isDraggingBlur = document.items[idx].isBlur
            needsDisplay = true
            return
        }

        if activeTool == .select {
            // Hit-test topmost shape body to select & move.
            if let hit = document.hitTestIndex(at: imgPt, tolerance: hitToleranceInImagePixels) {
                selectedIndex = hit
                dragBeforeSnapshot = document.items
                dragOriginalItem = document.items[hit]
                dragAnchor = imgPt
                activeResizeHandle = nil
                isDraggingBlur = document.items[hit].isBlur
                if let style = document.items[hit].style {
                    strokeStyle = style
                }
                onSelectionChanged?(document.items[hit])
            } else {
                selectedIndex = nil
                dragBeforeSnapshot = nil
                dragOriginalItem = nil
                dragAnchor = nil
                activeResizeHandle = nil
                isDraggingBlur = false
                onSelectionChanged?(nil)
            }
            needsDisplay = true
            return
        }

        // Starting a new drawing clears previous selection so the new shape gets clean focus.
        if selectedIndex != nil {
            selectedIndex = nil
            onSelectionChanged?(nil)
        }

        draftStart = imgPt
        draftCurrent = imgPt
        if activeTool == .freehand {
            draftFreehandPoints = [imgPt]
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let viewPt = convert(event.locationInWindow, from: nil)
        let imgPt = viewPointToImagePixel(viewPt)

        if let idx = selectedIndex, let orig = dragOriginalItem, let anchor = dragAnchor {
            if let handle = activeResizeHandle {
                document.replaceWithoutUndo(at: idx, with: orig.resized(handle: handle, to: imgPt))
            } else {
                let dx = imgPt.x - anchor.x
                let dy = imgPt.y - anchor.y
                document.replaceWithoutUndo(at: idx, with: orig.translated(dx: dx, dy: dy))
            }
            needsDisplay = true
            return
        }

        guard draftStart != nil else { return }
        draftCurrent = imgPt

        if activeTool == .freehand {
            if let last = draftFreehandPoints.last {
                if hypot(imgPt.x - last.x, imgPt.y - last.y) >= 2.0 {
                    draftFreehandPoints.append(imgPt)
                }
            } else {
                draftFreehandPoints.append(imgPt)
            }
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if let before = dragBeforeSnapshot {
            document.commitUndoSnapshot(before)
            if isDraggingBlur {
                rebakeBlurCacheIfNeeded()
            }
            onDocumentChanged?()
            dragBeforeSnapshot = nil
            dragOriginalItem = nil
            dragAnchor = nil
            activeResizeHandle = nil
            isDraggingBlur = false
            needsDisplay = true
            return
        }

        guard let start = draftStart else { return }
        let viewPt = convert(event.locationInWindow, from: nil)
        let end = viewPointToImagePixel(viewPt)

        let countBefore = document.items.count
        switch activeTool {
        case .select:
            break
        case .line:
            if hypot(end.x - start.x, end.y - start.y) >= 3.0 {
                document.append(.line(start: start, end: end, style: strokeStyle))
            }
        case .arrow:
            if hypot(end.x - start.x, end.y - start.y) >= 4.0 {
                document.append(.arrow(start: start, end: end, style: strokeStyle))
            }
        case .rectangle:
            let rect = AnnotationRenderer.normalizedRect(from: start, to: end)
            if rect.width >= 4.0 && rect.height >= 4.0 {
                document.append(.rectangle(rect: rect, style: strokeStyle))
            }
        case .freehand:
            if !draftFreehandPoints.isEmpty {
                document.append(.freehand(points: draftFreehandPoints, style: strokeStyle))
            }
        case .blur:
            let rect = AnnotationRenderer.normalizedRect(from: start, to: end)
            if rect.width >= 6.0 && rect.height >= 6.0 {
                let logicalSigma = StrokeStyle.blurRadiusPresets[blurStrengthPresetIndex]
                document.append(.blur(rect: rect, radius: logicalSigma * scaleFactor))
                rebakeBlurCacheIfNeeded()
            }
        }

        draftStart = nil
        draftCurrent = nil
        draftFreehandPoints.removeAll(keepingCapacity: false)

        // Auto-select the newly drawn shape AND switch back to the Select tool so the user can
        // immediately move, resize, recolor, re-weight, or delete it without switching tools manually.
        if document.items.count > countBefore {
            let newIndex = document.items.count - 1
            selectedIndex = newIndex
            activeTool = .select
            onToolChanged?(.select)
            onSelectionChanged?(document.items[newIndex])
        }

        needsDisplay = true
        onDocumentChanged?()
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        ctx.setFillColor(NSColor(calibratedWhite: 0.11, alpha: 1.0).cgColor)
        ctx.fill(bounds)

        let display = imageDisplayRect

        // Drop shadow under screenshot frame
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 10, color: NSColor.black.withAlphaComponent(0.45).cgColor)
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fill(display)
        ctx.restoreGState()

        // Layer 1: Cached GPU-blurred screenshot
        ctx.saveGState()
        ctx.interpolationQuality = .high
        ctx.draw(cachedRasterWithBlurs, in: display)

        // Map CoreGraphics context from view space into native image pixel space
        ctx.clip(to: display)
        ctx.translateBy(x: display.origin.x, y: display.origin.y)
        ctx.scaleBy(
            x: display.width / CGFloat(baseImage.width),
            y: display.height / CGFloat(baseImage.height)
        )

        // Layer 2: Committed vectors
        AnnotationRenderer.drawVectorItems(document.items, in: ctx, scaleMultiplier: scaleFactor)

        // Live draft preview
        if let start = draftStart, let current = draftCurrent {
            switch activeTool {
            case .select:
                break
            case .line:
                AnnotationRenderer.drawVectorItem(
                    .line(start: start, end: current, style: strokeStyle),
                    in: ctx,
                    scaleMultiplier: scaleFactor
                )
            case .arrow:
                AnnotationRenderer.drawVectorItem(
                    .arrow(start: start, end: current, style: strokeStyle),
                    in: ctx,
                    scaleMultiplier: scaleFactor
                )
            case .rectangle:
                let rect = AnnotationRenderer.normalizedRect(from: start, to: current)
                AnnotationRenderer.drawVectorItem(
                    .rectangle(rect: rect, style: strokeStyle),
                    in: ctx,
                    scaleMultiplier: scaleFactor
                )
            case .freehand:
                AnnotationRenderer.drawVectorItem(
                    .freehand(points: draftFreehandPoints, style: strokeStyle),
                    in: ctx,
                    scaleMultiplier: scaleFactor
                )
            case .blur:
                let rect = AnnotationRenderer.normalizedRect(from: start, to: current)
                drawDashedBox(rect, fillAlpha: 0.22, strokeColor: .white, in: ctx)
            }
        }

        // Selection outline & interactive resize/endpoint handles (on-screen only, never exported)
        if let selected = selectedItem {
            if case .line = selected {
                // Lines & arrows show crisp endpoint handles directly on start/end (no distracting box)
            } else if case .arrow = selected {
                // Endpoint handles drawn below
            } else {
                let box = selected.boundingBox
                drawDashedBox(
                    box,
                    fillAlpha: selected.isBlur && isDraggingBlur ? 0.16 : 0.0,
                    strokeColor: .systemBlue,
                    in: ctx
                )
            }
            drawSelectionHandles(for: selected.handles().map(\.point), in: ctx)
        }

        ctx.restoreGState()
    }

    private func drawDashedBox(
        _ rect: CGRect,
        fillAlpha: CGFloat,
        strokeColor: NSColor,
        in ctx: CGContext
    ) {
        ctx.saveGState()
        if fillAlpha > 0 {
            ctx.setFillColor(strokeColor.withAlphaComponent(fillAlpha).cgColor)
            ctx.fill(rect)
        }
        ctx.setStrokeColor(strokeColor.withAlphaComponent(0.92).cgColor)
        ctx.setLineWidth(1.5 * scaleFactor)
        ctx.setLineDash(phase: 0, lengths: [6 * scaleFactor, 4 * scaleFactor])
        ctx.stroke(rect)
        ctx.restoreGState()
    }

    private func drawSelectionHandles(for points: [CGPoint], in ctx: CGContext) {
        let size = 7.5 * scaleFactor
        ctx.saveGState()
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.setStrokeColor(NSColor.systemBlue.cgColor)
        ctx.setLineWidth(1.6 * scaleFactor)
        for pt in points {
            let handle = CGRect(x: pt.x - size / 2, y: pt.y - size / 2, width: size, height: size)
            ctx.fillEllipse(in: handle)
            ctx.strokeEllipse(in: handle)
        }
        ctx.restoreGState()
    }

    // MARK: - Metal CoreImage Blur Baking

    private func rebakeBlurCacheIfNeeded() {
        let blurs = document.blurRegions
        if blurs.count == lastBakedBlurs.count &&
            zip(blurs, lastBakedBlurs).allSatisfy({ $0.rect == $1.rect && $0.radius == $1.radius })
        {
            return
        }
        lastBakedBlurs = blurs

        guard !blurs.isEmpty else {
            cachedRasterWithBlurs = baseImage
            return
        }

        let extent = baseCIImage.extent
        var composed = baseCIImage

        for region in blurs {
            let clamped = baseCIImage.clampedToExtent()
            let blurFilter = CIFilter.gaussianBlur()
            blurFilter.inputImage = clamped
            blurFilter.radius = Float(region.radius)

            guard let blurred = blurFilter.outputImage?.cropped(to: region.rect.intersection(extent)) else {
                continue
            }
            composed = blurred.composited(over: composed)
        }

        if let baked = ciContext.createCGImage(composed, from: extent) {
            cachedRasterWithBlurs = baked
        }
    }
}
