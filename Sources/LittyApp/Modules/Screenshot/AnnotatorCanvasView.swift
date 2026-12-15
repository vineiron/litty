import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import LittyCore
import Metal

/// Two-layer AppKit + Metal-backed Core Image annotation canvas:
/// - Layer 1 (cached GPU raster): base screenshot + Gaussian blur regions (recomputed ONLY when blur changes).
/// - Layer 2 (live CoreGraphics vectors): Line, Arrow, Freehand rendered at native resolution.
final class AnnotatorCanvasView: NSView {
    private let baseImage: CGImage
    private let baseCIImage: CIImage
    private let scaleFactor: CGFloat
    private let ciContext: CIContext

    private var cachedRasterWithBlurs: CGImage
    private var lastBakedBlurs: [(rect: CGRect, radius: CGFloat)] = []

    private(set) var document = AnnotationDocument()
    var activeTool: AnnotationTool = .arrow
    var strokeStyle = StrokeStyle(color: .red, lineWidth: 3.5)
    var onDocumentChanged: (() -> Void)?

    // Live in-progress drag state (stored in image pixel coordinates)
    private var draftStart: CGPoint?
    private var draftCurrent: CGPoint?
    private var draftFreehandPoints: [CGPoint] = []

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

    func undo() {
        guard document.undo() else { return }
        rebakeBlurCacheIfNeeded()
        needsDisplay = true
        onDocumentChanged?()
    }

    func redo() {
        guard document.redo() else { return }
        rebakeBlurCacheIfNeeded()
        needsDisplay = true
        onDocumentChanged?()
    }

    func releaseCaches() {
        ciContext.clearCaches()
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

    // MARK: - Mouse Drawing

    override func mouseDown(with event: NSEvent) {
        let viewPt = convert(event.locationInWindow, from: nil)
        let imgPt = viewPointToImagePixel(viewPt)
        draftStart = imgPt
        draftCurrent = imgPt
        if activeTool == .freehand {
            draftFreehandPoints = [imgPt]
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard draftStart != nil else { return }
        let viewPt = convert(event.locationInWindow, from: nil)
        let imgPt = viewPointToImagePixel(viewPt)
        draftCurrent = imgPt

        if activeTool == .freehand {
            if let last = draftFreehandPoints.last {
                // Skip sub-2px jitter for ultra-smooth, lightweight paths.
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
        guard let start = draftStart else { return }
        let viewPt = convert(event.locationInWindow, from: nil)
        let end = viewPointToImagePixel(viewPt)

        switch activeTool {
        case .line:
            if hypot(end.x - start.x, end.y - start.y) >= 3.0 {
                document.append(.line(start: start, end: end, style: strokeStyle))
            }
        case .arrow:
            if hypot(end.x - start.x, end.y - start.y) >= 4.0 {
                document.append(.arrow(start: start, end: end, style: strokeStyle))
            }
        case .freehand:
            if !draftFreehandPoints.isEmpty {
                document.append(.freehand(points: draftFreehandPoints, style: strokeStyle))
            }
        case .blur:
            let rect = AnnotationRenderer.normalizedRect(from: start, to: end)
            if rect.width >= 6.0 && rect.height >= 6.0 {
                let blurRadius = max(12.0, 14.0 * scaleFactor)
                document.append(.blur(rect: rect, radius: blurRadius))
                rebakeBlurCacheIfNeeded()
            }
        }

        draftStart = nil
        draftCurrent = nil
        draftFreehandPoints.removeAll(keepingCapacity: false)
        needsDisplay = true
        onDocumentChanged?()
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        // Subtle dark canvas backdrop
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
            case .freehand:
                AnnotationRenderer.drawVectorItem(
                    .freehand(points: draftFreehandPoints, style: strokeStyle),
                    in: ctx,
                    scaleMultiplier: scaleFactor
                )
            case .blur:
                let rect = AnnotationRenderer.normalizedRect(from: start, to: current)
                ctx.setFillColor(NSColor.white.withAlphaComponent(0.22).cgColor)
                ctx.fill(rect)
                ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.85).cgColor)
                ctx.setLineWidth(1.5 * scaleFactor)
                ctx.setLineDash(phase: 0, lengths: [6 * scaleFactor, 4 * scaleFactor])
                ctx.stroke(rect)
            }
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
