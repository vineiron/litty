import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import LittyCore
import Metal

final class AnnotatorCanvasView: NSView, NSTextFieldDelegate {
    private let baseImage: CGImage
    private let baseCIImage: CIImage
    private let scaleFactor: CGFloat
    private let ciContext: CIContext

    private var cachedRasterWithBlurs: CGImage
    private var lastBakedBlurs: [(rect: CGRect, radius: CGFloat)] = []

    private(set) var document = AnnotationDocument()
    private(set) var selectedIndex: Int?
    var activeTool: AnnotationTool = .select
    var strokeStyle = StrokeStyle(color: .red, lineWidth: StrokeStyle.weightPresets[1])
    var blurStrengthPresetIndex: Int = 2
    var isSolidRedactMode: Bool = false
    var textSizePresetIndex: Int = 1
    var zoomLevel: CGFloat = 1.0 {
        didSet {
            let clamped = min(max(zoomLevel, 0.5), 3.0)
            if clamped != zoomLevel {
                zoomLevel = clamped
                return
            }
            guard zoomLevel != oldValue else { return }
            if inlineTextField != nil { updateInlineTextFieldLayout() }
            needsDisplay = true
            onZoomChanged?(zoomLevel)
        }
    }
    var onDocumentChanged: (() -> Void)?
    var onSelectionChanged: ((AnnotationItem?) -> Void)?
    var onToolChanged: ((AnnotationTool) -> Void)?
    var onCanvasSizeChanged: ((CGSize) -> Void)?
    var onCropStateChanged: ((Bool) -> Void)?
    var onZoomChanged: ((CGFloat) -> Void)?

    private var draftStart: CGPoint?
    private var draftCurrent: CGPoint?
    private var draftFreehandPoints: [CGPoint] = []

    private var dragBeforeSnapshot: [AnnotationItem]?
    private var dragOriginalItem: AnnotationItem?
    private var dragAnchor: CGPoint?
    private var activeResizeHandle: AnnotationItem.Handle?
    private var isDraggingBlur: Bool = false

    private(set) var pendingCropRect: CGRect?
    private var cropDragHandle: AnnotationItem.Handle?
    private var cropDragAnchor: CGPoint?
    private var cropDragOriginal: CGRect?
    private var isDrawingNewCrop: Bool = false

    private var inlineTextField: NSTextField?
    private var editingTextOriginTopLeft: CGPoint?
    private var editingExistingTextIndex: Int?
    private var editingTextFontSize: CGFloat = StrokeStyle.fontSizePresets[1]

    var isEditingText: Bool {
        inlineTextField != nil
    }

    var hasPendingCrop: Bool {
        pendingCropRect != nil
    }

    var activeImageSize: CGSize {
        activeImageRect.size
    }

    private var fullImageSize: CGSize {
        CGSize(width: CGFloat(baseImage.width), height: CGFloat(baseImage.height))
    }

    private var activeImageRect: CGRect {
        document.effectiveCropRect(imageSize: fullImageSize)
    }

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

    func applyColor(_ color: AnnotationColor) {
        strokeStyle.color = color
        if let field = inlineTextField {
            field.textColor = nsColor(for: color)
            field.needsDisplay = true
        }
        if let idx = selectedIndex, document.items.indices.contains(idx) {
            let updated = document.items[idx].withColor(color)
            if updated != document.items[idx] {
                document.replace(at: idx, with: updated)
                needsDisplay = true
                onDocumentChanged?()
            }
        }
    }

    var strokeWeightPresetIndex: Int {
        StrokeStyle.weightPresets.firstIndex(where: { abs($0 - strokeStyle.lineWidth) < 0.25 }) ?? 1
    }

    func applySolidRedactMode(_ solid: Bool) {
        isSolidRedactMode = solid
        if let idx = selectedIndex, document.items.indices.contains(idx) {
            let current = document.items[idx]
            guard current.isBlurOrRedact else { return }
            let updated: AnnotationItem
            if solid {
                updated = current.asSolidRedact()
            } else {
                let logicalSigma = StrokeStyle.blurRadiusPresets[blurStrengthPresetIndex]
                updated = current.withBlurRadius(logicalSigma * scaleFactor)
            }
            if updated != current {
                document.replace(at: idx, with: updated)
                rebakeBlurCacheIfNeeded()
                needsDisplay = true
                onSelectionChanged?(updated)
                onDocumentChanged?()
            }
        }
    }

    func applyStrengthPreset(index: Int) {
        let clamped = min(max(index, 0), StrokeStyle.weightPresets.count - 1)
        let width = StrokeStyle.weightPresets[clamped]
        let blurPixels = StrokeStyle.blurRadiusPresets[clamped] * scaleFactor
        let fontSize = StrokeStyle.fontSizePresets[clamped]

        if (activeTool == .blur && !isSolidRedactMode) || selectedItem?.isBlur == true {
            blurStrengthPresetIndex = clamped
        } else if activeTool == .text || selectedItem?.isText == true {
            textSizePresetIndex = clamped
        } else if activeTool != .blur && selectedItem?.isRedact != true {
            strokeStyle.lineWidth = width
        }

        if inlineTextField != nil {
            editingTextFontSize = fontSize
            updateInlineTextFieldLayout()
        }

        if let idx = selectedIndex, document.items.indices.contains(idx) {
            let current = document.items[idx]
            let updated: AnnotationItem
            if current.isBlur {
                updated = current.withBlurRadius(blurPixels)
            } else if current.isRedact {
                updated = current
            } else if case let .text(_, content, _, _, _) = current {
                let measured = AnnotationRenderer.measureText(
                    content,
                    fontSize: fontSize,
                    scaleMultiplier: scaleFactor
                )
                updated = current.withTextFontSize(fontSize, measuredSize: measured)
            } else {
                updated = current.withLineWidth(width)
            }
            if updated != current {
                document.replace(at: idx, with: updated)
                if current.isBlur || updated.isBlur {
                    rebakeBlurCacheIfNeeded()
                }
                needsDisplay = true
                onSelectionChanged?(updated)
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

    func fontSizePresetIndex(for fontSize: CGFloat) -> Int {
        var bestIdx = 1
        var bestDist = CGFloat.greatestFiniteMagnitude
        for (idx, preset) in StrokeStyle.fontSizePresets.enumerated() {
            let dist = abs(preset - fontSize)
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
        commitInlineTextIfNeeded()
        cancelPendingCrop()
        let prevSize = activeImageSize
        guard document.undo() else { return }
        clampSelection()
        rebakeBlurCacheIfNeeded()
        needsDisplay = true
        if activeImageSize != prevSize {
            onCanvasSizeChanged?(activeImageSize)
        }
        onSelectionChanged?(selectedItem)
        onDocumentChanged?()
    }

    func redo() {
        commitInlineTextIfNeeded()
        cancelPendingCrop()
        let prevSize = activeImageSize
        guard document.redo() else { return }
        clampSelection()
        rebakeBlurCacheIfNeeded()
        needsDisplay = true
        if activeImageSize != prevSize {
            onCanvasSizeChanged?(activeImageSize)
        }
        onSelectionChanged?(selectedItem)
        onDocumentChanged?()
    }

    @discardableResult
    func commitPendingCrop() -> Bool {
        guard let crop = pendingCropRect?.standardized.integral else { return false }
        let clamped = crop.intersection(activeImageRect).integral
        pendingCropRect = nil
        cropDragHandle = nil
        cropDragAnchor = nil
        cropDragOriginal = nil
        isDrawingNewCrop = false
        onCropStateChanged?(false)

        guard clamped.width >= 16, clamped.height >= 16 else {
            needsDisplay = true
            return false
        }

        document.setCropRect(clamped)
        activeTool = .select
        onToolChanged?(.select)
        onCanvasSizeChanged?(activeImageSize)
        onDocumentChanged?()
        needsDisplay = true
        return true
    }

    @discardableResult
    func cancelPendingCrop() -> Bool {
        guard pendingCropRect != nil else { return false }
        pendingCropRect = nil
        cropDragHandle = nil
        cropDragAnchor = nil
        cropDragOriginal = nil
        isDrawingNewCrop = false
        onCropStateChanged?(false)
        needsDisplay = true
        return true
    }

    func prepareToolSwitch(to newTool: AnnotationTool) {
        if inlineTextField != nil {
            commitInlineTextIfNeeded()
        }
        if newTool != .crop && pendingCropRect != nil {
            cancelPendingCrop()
        }
        if newTool == .crop && selectedIndex != nil {
            selectedIndex = nil
            onSelectionChanged?(nil)
        }
        activeTool = newTool
        needsDisplay = true
    }

    func commitInlineTextIfNeeded() {
        guard let field = inlineTextField else { return }
        let raw = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let topLeft = editingTextOriginTopLeft ?? .zero
        let existingIdx = editingExistingTextIndex
        let fontSize = editingTextFontSize
        teardownInlineTextField()

        if let idx = existingIdx, document.items.indices.contains(idx) {
            if raw.isEmpty {
                document.remove(at: idx)
                selectedIndex = nil
                onSelectionChanged?(nil)
            } else {
                let measured = AnnotationRenderer.measureText(
                    raw,
                    fontSize: fontSize,
                    scaleMultiplier: scaleFactor
                )
                let active = activeImageRect
                let clampedX = min(max(topLeft.x, active.minX), max(active.minX, active.maxX - measured.width))
                let clampedY = min(max(topLeft.y - measured.height, active.minY), max(active.minY, active.maxY - measured.height))
                let updated = AnnotationItem.text(
                    origin: CGPoint(x: clampedX, y: clampedY),
                    content: raw,
                    fontSize: fontSize,
                    color: strokeStyle.color,
                    size: measured
                )
                document.replace(at: idx, with: updated)
                selectedIndex = idx
                onSelectionChanged?(updated)
            }
            activeTool = .select
            onToolChanged?(.select)
            onDocumentChanged?()
            needsDisplay = true
            return
        }

        guard !raw.isEmpty else {
            needsDisplay = true
            return
        }

        let measured = AnnotationRenderer.measureText(
            raw,
            fontSize: fontSize,
            scaleMultiplier: scaleFactor
        )
        let active = activeImageRect
        let clampedX = min(max(topLeft.x, active.minX), max(active.minX, active.maxX - measured.width))
        let clampedY = min(max(topLeft.y - measured.height, active.minY), max(active.minY, active.maxY - measured.height))
        let origin = CGPoint(x: clampedX, y: clampedY)
        let item = AnnotationItem.text(
            origin: origin,
            content: raw,
            fontSize: fontSize,
            color: strokeStyle.color,
            size: measured
        )
        document.append(item)
        let newIdx = document.items.count - 1
        selectedIndex = newIdx
        activeTool = .select
        onToolChanged?(.select)
        onSelectionChanged?(item)
        onDocumentChanged?()
        needsDisplay = true
    }

    func cancelInlineTextEdit() {
        guard inlineTextField != nil else { return }
        teardownInlineTextField()
        needsDisplay = true
    }

    func releaseCaches() {
        teardownInlineTextField()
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

    func renderFlattenedImage() -> CGImage? {
        commitInlineTextIfNeeded()
        if pendingCropRect != nil {
            _ = commitPendingCrop()
        }
        rebakeBlurCacheIfNeeded()

        let crop = activeImageRect
        let width = max(1, Int(round(crop.width)))
        let height = max(1, Int(round(crop.height)))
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
        ctx.translateBy(x: -crop.minX, y: -crop.minY)
        ctx.draw(
            cachedRasterWithBlurs,
            in: CGRect(x: 0, y: 0, width: baseImage.width, height: baseImage.height)
        )
        AnnotationRenderer.drawVectorItems(document.items, in: ctx, scaleMultiplier: scaleFactor)
        return ctx.makeImage()
    }

    private var imageDisplayRect: CGRect {
        let padding: CGFloat = 20
        let bottomClearance: CGFloat = 54
        let avail = CGRect(
            x: bounds.minX + padding,
            y: bounds.minY + bottomClearance,
            width: max(1, bounds.width - padding * 2),
            height: max(1, bounds.height - padding - bottomClearance)
        )
        guard avail.width > 1, avail.height > 1 else { return bounds }

        let active = activeImageRect
        let imgW = max(1, active.width)
        let imgH = max(1, active.height)
        let baseScale = min(avail.width / imgW, avail.height / imgH)
        let scale = baseScale * zoomLevel
        let drawW = imgW * scale
        let drawH = imgH * scale

        return CGRect(
            x: round(avail.midX - drawW / 2.0),
            y: round(avail.midY - drawH / 2.0),
            width: round(drawW),
            height: round(drawH)
        )
    }

    override func magnify(with event: NSEvent) {
        zoomLevel = min(max(zoomLevel * (1.0 + event.magnification), 0.5), 3.0)
    }

    private func viewPointToImagePixel(_ pt: CGPoint) -> CGPoint {
        let display = imageDisplayRect
        let active = activeImageRect
        guard display.width > 0, display.height > 0 else { return active.origin }

        let normX = min(max((pt.x - display.minX) / display.width, 0), 1)
        let normY = min(max((pt.y - display.minY) / display.height, 0), 1)
        return CGPoint(
            x: active.minX + normX * active.width,
            y: active.minY + normY * active.height
        )
    }

    private func imagePixelToViewPoint(_ pt: CGPoint) -> CGPoint {
        let display = imageDisplayRect
        let active = activeImageRect
        guard active.width > 0, active.height > 0 else { return display.origin }

        let normX = (pt.x - active.minX) / active.width
        let normY = (pt.y - active.minY) / active.height
        return CGPoint(
            x: display.minX + normX * display.width,
            y: display.minY + normY * display.height
        )
    }

    private var hitToleranceInImagePixels: CGFloat {
        let display = imageDisplayRect
        let active = activeImageRect
        guard display.width > 0 else { return 14.0 }
        let pixelsPerPoint = active.width / display.width
        return max(12.0, 10.0 * pixelsPerPoint)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if inlineTextField != nil {
            updateInlineTextFieldLayout()
        }
    }

    override func mouseDown(with event: NSEvent) {
        let viewPt = convert(event.locationInWindow, from: nil)
        let imgPt = viewPointToImagePixel(viewPt)

        if inlineTextField != nil {
            commitInlineTextIfNeeded()
        }

        if activeTool == .crop {
            handleCropMouseDown(imgPt: imgPt, clickCount: event.clickCount)
            return
        }

        if activeTool == .text {
            if selectedIndex != nil {
                selectedIndex = nil
                onSelectionChanged?(nil)
            }
            beginInlineTextEdit(atTopLeft: imgPt, existingIndex: nil, initialText: "")
            return
        }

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
            if let hit = document.hitTestIndex(at: imgPt, tolerance: hitToleranceInImagePixels) {
                if event.clickCount == 2, case let .text(origin, content, fontSize, color, size) = document.items[hit] {
                    selectedIndex = hit
                    strokeStyle.color = color
                    editingTextFontSize = fontSize
                    textSizePresetIndex = fontSizePresetIndex(for: fontSize)
                    onSelectionChanged?(document.items[hit])
                    beginInlineTextEdit(
                        atTopLeft: CGPoint(x: origin.x, y: origin.y + size.height),
                        existingIndex: hit,
                        initialText: content
                    )
                    return
                }
                selectedIndex = hit
                dragBeforeSnapshot = document.items
                dragOriginalItem = document.items[hit]
                dragAnchor = imgPt
                activeResizeHandle = nil
                isDraggingBlur = document.items[hit].isBlur
                if let style = document.items[hit].style {
                    strokeStyle = style
                } else if let c = document.items[hit].color {
                    strokeStyle.color = c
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

        if activeTool == .crop {
            handleCropMouseDragged(imgPt: imgPt)
            return
        }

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
        if activeTool == .crop {
            handleCropMouseUp()
            return
        }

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
        case .select, .text, .crop:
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
                if isSolidRedactMode {
                    document.append(.redact(rect: rect))
                } else {
                    let logicalSigma = StrokeStyle.blurRadiusPresets[blurStrengthPresetIndex]
                    document.append(.blur(rect: rect, radius: logicalSigma * scaleFactor))
                    rebakeBlurCacheIfNeeded()
                }
            }
        }

        draftStart = nil
        draftCurrent = nil
        draftFreehandPoints.removeAll(keepingCapacity: false)

        if document.items.count > countBefore {
            let newIndex = document.items.count - 1
            selectedIndex = newIndex
            let keepSticky = (activeTool == .freehand || activeTool == .blur)
            if !keepSticky {
                activeTool = .select
                onToolChanged?(.select)
            }
            onSelectionChanged?(document.items[newIndex])
        }

        needsDisplay = true
        onDocumentChanged?()
    }

    private func handleCropMouseDown(imgPt: CGPoint, clickCount: Int) {
        if let existing = pendingCropRect {
            let tol = hitToleranceInImagePixels * 1.4
            let corners: [(AnnotationItem.Handle, CGPoint)] = [
                (.bottomLeft, CGPoint(x: existing.minX, y: existing.minY)),
                (.bottomRight, CGPoint(x: existing.maxX, y: existing.minY)),
                (.topLeft, CGPoint(x: existing.minX, y: existing.maxY)),
                (.topRight, CGPoint(x: existing.maxX, y: existing.maxY)),
            ]
            for (handle, pt) in corners {
                if hypot(imgPt.x - pt.x, imgPt.y - pt.y) <= tol {
                    cropDragHandle = handle
                    cropDragAnchor = imgPt
                    cropDragOriginal = existing
                    isDrawingNewCrop = false
                    needsDisplay = true
                    return
                }
            }
            if existing.contains(imgPt) {
                if clickCount == 2 {
                    _ = commitPendingCrop()
                    return
                }
                cropDragHandle = nil
                cropDragAnchor = imgPt
                cropDragOriginal = existing
                isDrawingNewCrop = false
                needsDisplay = true
                return
            }
        }

        isDrawingNewCrop = true
        cropDragHandle = nil
        cropDragAnchor = imgPt
        cropDragOriginal = nil
        pendingCropRect = CGRect(origin: imgPt, size: .zero)
        onCropStateChanged?(true)
        needsDisplay = true
    }

    private func handleCropMouseDragged(imgPt: CGPoint) {
        let active = activeImageRect
        let clampedPt = CGPoint(
            x: min(max(imgPt.x, active.minX), active.maxX),
            y: min(max(imgPt.y, active.minY), active.maxY)
        )

        if isDrawingNewCrop, let anchor = cropDragAnchor {
            pendingCropRect = AnnotationRenderer.normalizedRect(from: anchor, to: clampedPt)
            needsDisplay = true
            return
        }

        guard let orig = cropDragOriginal, let anchor = cropDragAnchor else { return }

        if let handle = cropDragHandle {
            let fixed: CGPoint = switch handle {
            case .bottomLeft: CGPoint(x: orig.maxX, y: orig.maxY)
            case .bottomRight: CGPoint(x: orig.minX, y: orig.maxY)
            case .topLeft: CGPoint(x: orig.maxX, y: orig.minY)
            case .topRight: CGPoint(x: orig.minX, y: orig.minY)
            case .start, .end: orig.origin
            }
            let raw = AnnotationRenderer.normalizedRect(from: fixed, to: clampedPt)
            let w = max(16.0, raw.width)
            let h = max(16.0, raw.height)
            let x = min(max(raw.minX, active.minX), active.maxX - w)
            let y = min(max(raw.minY, active.minY), active.maxY - h)
            pendingCropRect = CGRect(x: x, y: y, width: w, height: h)
        } else {
            let dx = clampedPt.x - anchor.x
            let dy = clampedPt.y - anchor.y
            let x = min(max(orig.minX + dx, active.minX), active.maxX - orig.width)
            let y = min(max(orig.minY + dy, active.minY), active.maxY - orig.height)
            pendingCropRect = CGRect(x: x, y: y, width: orig.width, height: orig.height)
        }
        needsDisplay = true
    }

    private func handleCropMouseUp() {
        isDrawingNewCrop = false
        cropDragHandle = nil
        cropDragAnchor = nil
        cropDragOriginal = nil

        if let crop = pendingCropRect, (crop.width < 16 || crop.height < 16) {
            pendingCropRect = nil
            onCropStateChanged?(false)
        }
        needsDisplay = true
    }

    private func beginInlineTextEdit(
        atTopLeft topLeft: CGPoint,
        existingIndex: Int?,
        initialText: String
    ) {
        teardownInlineTextField()
        editingTextOriginTopLeft = topLeft
        editingExistingTextIndex = existingIndex
        if existingIndex == nil {
            editingTextFontSize = StrokeStyle.fontSizePresets[textSizePresetIndex]
        }

        let field = NSTextField(string: initialText)
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = true
        field.backgroundColor = NSColor(white: 0.05, alpha: 0.55)
        field.focusRingType = .none
        field.wantsLayer = true
        field.layer?.cornerRadius = 4
        field.layer?.borderWidth = 1.0
        field.layer?.borderColor = NSColor.systemBlue.withAlphaComponent(0.9).cgColor
        field.textColor = nsColor(for: strokeStyle.color)
        field.delegate = self
        field.placeholderString = "Type text…"
        addSubview(field)
        inlineTextField = field

        updateInlineTextFieldLayout()
        window?.makeFirstResponder(field)
        if let editor = field.currentEditor() {
            editor.selectedRange = NSRange(location: initialText.count, length: 0)
        }
        needsDisplay = true
    }

    private func updateInlineTextFieldLayout() {
        guard let field = inlineTextField, let topLeft = editingTextOriginTopLeft else { return }
        let display = imageDisplayRect
        let active = activeImageRect
        guard active.width > 0 else { return }

        let viewScale = display.width / active.width
        let visualFontSize = max(10.0, editingTextFontSize * scaleFactor * viewScale)
        field.font = NSFont.systemFont(ofSize: visualFontSize, weight: .bold)

        let topLeftView = imagePixelToViewPoint(topLeft)
        let sample = field.stringValue.isEmpty ? "Type text…" : field.stringValue
        let textAttrs: [NSAttributedString.Key: Any] = [.font: field.font ?? NSFont.systemFont(ofSize: 16, weight: .bold)]
        let measuredW = ceil((sample as NSString).size(withAttributes: textAttrs).width) + 18
        let lineH = ceil(visualFontSize * 1.38) + 6

        let maxAllowedW = max(80, display.maxX - topLeftView.x - 4)
        let width = min(max(measuredW, 96), maxAllowedW)
        let x = min(max(topLeftView.x, display.minX + 2), max(display.minX + 2, display.maxX - width - 2))
        let y = min(max(topLeftView.y - lineH, display.minY + 2), max(display.minY + 2, display.maxY - lineH - 2))
        field.frame = NSRect(x: round(x), y: round(y), width: round(width), height: round(lineH))
    }

    private func teardownInlineTextField() {
        inlineTextField?.delegate = nil
        inlineTextField?.removeFromSuperview()
        inlineTextField = nil
        editingTextOriginTopLeft = nil
        editingExistingTextIndex = nil
        window?.makeFirstResponder(self)
    }

    func controlTextDidChange(_ obj: Notification) {
        updateInlineTextFieldLayout()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            commitInlineTextIfNeeded()
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            cancelInlineTextEdit()
            return true
        }
        return false
    }

    private func nsColor(for color: AnnotationColor) -> NSColor {
        NSColor(srgbRed: color.r, green: color.g, blue: color.b, alpha: color.a)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        ctx.setFillColor(NSColor(red: 0.063, green: 0.067, blue: 0.082, alpha: 1.0).cgColor)
        ctx.fill(bounds)

        ctx.saveGState()
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.052).cgColor)
        let step: CGFloat = 16
        let startX = floor(dirtyRect.minX / step) * step
        let startY = floor(dirtyRect.minY / step) * step
        var y = startY
        while y <= dirtyRect.maxY {
            var x = startX
            while x <= dirtyRect.maxX {
                ctx.fillEllipse(in: CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5))
                x += step
            }
            y += step
        }
        ctx.restoreGState()

        let display = imageDisplayRect
        let active = activeImageRect
        let scaleX = display.width / max(1, active.width)
        let scaleY = display.height / max(1, active.height)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 18, color: NSColor.black.withAlphaComponent(0.58).cgColor)
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fill(display)
        ctx.restoreGState()

        ctx.saveGState()
        ctx.clip(to: display)
        ctx.interpolationQuality = .high
        ctx.translateBy(
            x: display.origin.x - active.minX * scaleX,
            y: display.origin.y - active.minY * scaleY
        )
        ctx.scaleBy(x: scaleX, y: scaleY)

        ctx.draw(
            cachedRasterWithBlurs,
            in: CGRect(x: 0, y: 0, width: baseImage.width, height: baseImage.height)
        )

        for (idx, item) in document.items.enumerated() {
            if editingExistingTextIndex == idx { continue }
            AnnotationRenderer.drawVectorItem(item, in: ctx, scaleMultiplier: scaleFactor)
        }

        if let start = draftStart, let current = draftCurrent {
            switch activeTool {
            case .select, .text, .crop:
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
                if isSolidRedactMode {
                    AnnotationRenderer.drawVectorItem(.redact(rect: rect), in: ctx, scaleMultiplier: scaleFactor)
                } else {
                    drawDashedBox(rect, fillAlpha: 0.22, strokeColor: .white, in: ctx)
                }
            }
        }

        if let selected = selectedItem, editingExistingTextIndex != selectedIndex {
            if case .line = selected {
            } else if case .arrow = selected {
            } else {
                let box = selected.boundingBox
                drawDashedBox(
                    box,
                    fillAlpha: selected.isBlur && isDraggingBlur ? 0.16 : 0.0,
                    strokeColor: .systemBlue,
                    in: ctx
                )
            }
            let handlePts = selected.handles().map(\.point)
            if !handlePts.isEmpty {
                drawSelectionHandles(for: handlePts, in: ctx)
            }
        }

        if let crop = pendingCropRect, crop.width >= 2, crop.height >= 2 {
            drawCropOverlay(crop, inActiveRect: active, ctx: ctx)
        }

        ctx.restoreGState()

        ctx.saveGState()
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.11).cgColor)
        ctx.setLineWidth(1.0)
        ctx.stroke(display.insetBy(dx: -0.5, dy: -0.5))
        ctx.restoreGState()

        if let crop = pendingCropRect, crop.width >= 16, crop.height >= 16 {
            drawCropDimensionPill(crop, ctx: ctx)
        }
    }

    private func drawCropOverlay(_ crop: CGRect, inActiveRect active: CGRect, ctx: CGContext) {
        let std = crop.standardized
        ctx.saveGState()
        let path = CGMutablePath()
        path.addRect(active)
        path.addRect(std)
        ctx.addPath(path)
        ctx.setFillColor(NSColor.black.withAlphaComponent(0.56).cgColor)
        ctx.fillPath(using: .evenOdd)

        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.92).cgColor)
        ctx.setLineWidth(1.5 * scaleFactor)
        ctx.stroke(std)

        let arm = min(14.0 * scaleFactor, min(std.width, std.height) * 0.35)
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(3.0 * scaleFactor)
        ctx.setLineCap(.square)

        let corners: [(CGPoint, CGFloat, CGFloat)] = [
            (CGPoint(x: std.minX, y: std.minY), 1, 1),
            (CGPoint(x: std.maxX, y: std.minY), -1, 1),
            (CGPoint(x: std.minX, y: std.maxY), 1, -1),
            (CGPoint(x: std.maxX, y: std.maxY), -1, -1),
        ]
        for (pt, dx, dy) in corners {
            ctx.move(to: CGPoint(x: pt.x + dx * arm, y: pt.y))
            ctx.addLine(to: pt)
            ctx.addLine(to: CGPoint(x: pt.x, y: pt.y + dy * arm))
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private func drawCropDimensionPill(_ crop: CGRect, ctx: CGContext) {
        let std = crop.standardized
        let topLeft = imagePixelToViewPoint(CGPoint(x: std.minX, y: std.maxY))
        let labelText = "\(Int(round(std.width))) × \(Int(round(std.height)))"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.95),
        ]
        let str = NSAttributedString(string: labelText, attributes: attrs)
        let size = str.size()
        let pillW = ceil(size.width) + 16
        let pillH: CGFloat = 22
        let pillX = min(max(topLeft.x, 12), bounds.width - pillW - 12)
        let pillY = min(topLeft.y + 6, bounds.height - pillH - 8)
        let pillRect = CGRect(x: round(pillX), y: round(pillY), width: pillW, height: pillH)

        ctx.saveGState()
        let pillPath = CGPath(roundedRect: pillRect, cornerWidth: pillH / 2, cornerHeight: pillH / 2, transform: nil)
        ctx.addPath(pillPath)
        ctx.setFillColor(NSColor(white: 0.08, alpha: 0.88).cgColor)
        ctx.fillPath()
        ctx.addPath(pillPath)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
        ctx.setLineWidth(0.75)
        ctx.strokePath()

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        str.draw(at: CGPoint(x: pillRect.midX - size.width / 2, y: pillRect.midY - size.height / 2))
        NSGraphicsContext.restoreGraphicsState()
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
