import CoreGraphics
import Testing
@testable import LittyCore

@Suite("Screenshot Annotation Document & Renderer")
struct AnnotationDocumentTests {
    @Test func `Append, undo, redo, and branching history behave deterministically`() {
        var doc = AnnotationDocument()
        let style = StrokeStyle(color: .red, lineWidth: 4.0)
        let line = AnnotationItem.line(start: .zero, end: CGPoint(x: 100, y: 100), style: style)
        let arrow = AnnotationItem.arrow(start: .zero, end: CGPoint(x: 50, y: 80), style: style)
        let blur = AnnotationItem.blur(rect: CGRect(x: 10, y: 10, width: 80, height: 40), radius: 18)

        #expect(!doc.canUndo)
        #expect(!doc.canRedo)

        doc.append(line)
        doc.append(blur)
        #expect(doc.items.count == 2)
        #expect(doc.blurRegions.count == 1)
        #expect(doc.canUndo)

        let didUndo1 = doc.undo()
        #expect(didUndo1)
        #expect(doc.items == [line])
        #expect(doc.blurRegions.isEmpty)
        #expect(doc.canRedo)

        let didRedo = doc.redo()
        #expect(didRedo)
        #expect(doc.items == [line, blur])
        #expect(!doc.canRedo)

        let didUndo2 = doc.undo()
        #expect(didUndo2)
        doc.append(arrow)
        #expect(doc.items == [line, arrow])
        #expect(!doc.canRedo)
    }

    @Test func `Hit-testing selects topmost overlapping shape and rectangle border`() {
        let style = StrokeStyle(color: .red, lineWidth: 4.0)
        var doc = AnnotationDocument()
        doc.append(.rectangle(rect: CGRect(x: 100, y: 100, width: 200, height: 120), style: style))
        doc.append(.arrow(start: CGPoint(x: 100, y: 100), end: CGPoint(x: 200, y: 100), style: style))

        #expect(doc.hitTestIndex(at: CGPoint(x: 150, y: 100)) == 1)

        #expect(doc.hitTestIndex(at: CGPoint(x: 250, y: 220)) == 0)

        #expect(doc.hitTestIndex(at: CGPoint(x: 200, y: 160)) == nil)
    }

    @Test func `Recoloring, re-weighting, moving, and deleting support clean undo`() {
        var doc = AnnotationDocument()
        let rect = AnnotationItem.rectangle(
            rect: CGRect(x: 10, y: 20, width: 100, height: 50),
            style: StrokeStyle(color: .red, lineWidth: 3.5)
        )
        doc.append(rect)

        doc.replace(at: 0, with: doc.items[0].withColor(.blue))
        #expect(doc.items[0].style?.color == .blue)

        doc.replace(at: 0, with: doc.items[0].withLineWidth(10.0))
        #expect(doc.items[0].style?.lineWidth == 10.0)

        let beforeDrag = doc.items
        doc.replaceWithoutUndo(at: 0, with: doc.items[0].translated(dx: 30, dy: 40))
        doc.commitUndoSnapshot(beforeDrag)
        #expect(doc.items[0].boundingBox == CGRect(x: 40, y: 60, width: 100, height: 50))

        let undoneDrag = doc.undo()
        #expect(undoneDrag)
        #expect(doc.items[0].boundingBox == CGRect(x: 10, y: 20, width: 100, height: 50))

        let removed = doc.remove(at: 0)
        #expect(removed != nil)
        #expect(doc.items.isEmpty)
        let undoneDelete = doc.undo()
        #expect(undoneDelete)
        #expect(doc.items.count == 1)
    }

    @Test func `Handles resize rectangles, re-aim arrows, and scale freehand strokes`() {
        let style = StrokeStyle(color: .red, lineWidth: 3.5)

        let arrow = AnnotationItem.arrow(start: CGPoint(x: 10, y: 10), end: CGPoint(x: 100, y: 100), style: style)
        #expect(arrow.hitTestHandle(CGPoint(x: 100, y: 100)) == .end)
        let reaimed = arrow.resized(handle: .end, to: CGPoint(x: 200, y: 50))
        #expect(reaimed == .arrow(start: CGPoint(x: 10, y: 10), end: CGPoint(x: 200, y: 50), style: style))

        let rect = AnnotationItem.rectangle(rect: CGRect(x: 20, y: 30, width: 100, height: 60), style: style)
        #expect(rect.hitTestHandle(CGPoint(x: 120, y: 90)) == .topRight)
        let expanded = rect.resized(handle: .topRight, to: CGPoint(x: 220, y: 150))
        #expect(expanded.boundingBox == CGRect(x: 20, y: 30, width: 200, height: 120))

        let free = AnnotationItem.freehand(
            points: [CGPoint(x: 0, y: 0), CGPoint(x: 50, y: 50), CGPoint(x: 100, y: 100)],
            style: style
        )
        let scaled = free.resized(handle: .topRight, to: CGPoint(x: 200, y: 200))
        #expect(scaled.boundingBox == CGRect(x: 0, y: 0, width: 200, height: 200))
    }

    @Test func `Normalized rect handles reversed drag directions`() {
        let rect = AnnotationRenderer.normalizedRect(
            from: CGPoint(x: 200, y: 150),
            to: CGPoint(x: 50, y: 20)
        )
        #expect(rect == CGRect(x: 50, y: 20, width: 150, height: 130))
    }

    @Test func `CoreGraphics renderer draws line, arrow, rectangle, and freehand onto bitmap`() throws {
        let width = 200
        let height = 200
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(
            CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )

        let items: [AnnotationItem] = [
            .line(start: CGPoint(x: 10, y: 10), end: CGPoint(x: 180, y: 10), style: StrokeStyle(color: .red, lineWidth: 4)),
            .arrow(start: CGPoint(x: 20, y: 40), end: CGPoint(x: 160, y: 160), style: StrokeStyle(color: .blue, lineWidth: 5)),
            .rectangle(rect: CGRect(x: 30, y: 50, width: 110, height: 80), style: StrokeStyle(color: .orange, lineWidth: 4)),
            .freehand(points: [CGPoint(x: 10, y: 180), CGPoint(x: 50, y: 140), CGPoint(x: 100, y: 190)], style: StrokeStyle(color: .green, lineWidth: 3)),
            .text(
                origin: CGPoint(x: 20, y: 120),
                content: "Check this",
                fontSize: 18,
                color: .white,
                size: AnnotationRenderer.measureText("Check this", fontSize: 18)
            ),
        ]

        AnnotationRenderer.drawVectorItems(items, in: ctx)
        let image = try #require(ctx.makeImage())
        #expect(image.width == width)
        #expect(image.height == height)
    }

    @Test func `Text annotations measure, recolor, resize, hit-test, and translate cleanly`() {
        let initialSize = AnnotationRenderer.measureText("Hello Litty", fontSize: 18)
        #expect(initialSize.width > 30)
        #expect(initialSize.height > 16)

        let text = AnnotationItem.text(
            origin: CGPoint(x: 40, y: 60),
            content: "Hello Litty",
            fontSize: 18,
            color: .red,
            size: initialSize
        )
        #expect(text.isText)
        #expect(text.color == .red)
        #expect(text.hitTest(CGPoint(x: 50, y: 70)))
        #expect(!text.hitTest(CGPoint(x: 500, y: 500)))

        let recolored = text.withColor(.blue)
        #expect(recolored.color == .blue)

        let largerSize = AnnotationRenderer.measureText("Hello Litty", fontSize: 34)
        #expect(largerSize.height > initialSize.height)
        let resized = text.withTextFontSize(34, measuredSize: largerSize)
        #expect(resized.boundingBox.size == largerSize)

        let moved = text.translated(dx: 25, dy: -10)
        #expect(moved.boundingBox.origin == CGPoint(x: 65, y: 50))
    }

    @Test func `Crop rect participates in undo, redo, and safe image clamping`() {
        var doc = AnnotationDocument()
        let fullSize = CGSize(width: 1000, height: 600)
        #expect(doc.effectiveCropRect(imageSize: fullSize) == CGRect(x: 0, y: 0, width: 1000, height: 600))

        doc.setCropRect(CGRect(x: 100, y: 50, width: 500, height: 300))
        #expect(doc.canUndo)
        #expect(doc.effectiveCropRect(imageSize: fullSize) == CGRect(x: 100, y: 50, width: 500, height: 300))

        let didUndo = doc.undo()
        #expect(didUndo)
        #expect(doc.cropRect == nil)
        #expect(doc.effectiveCropRect(imageSize: fullSize) == CGRect(x: 0, y: 0, width: 1000, height: 600))

        let didRedo = doc.redo()
        #expect(didRedo)
        #expect(doc.effectiveCropRect(imageSize: fullSize) == CGRect(x: 100, y: 50, width: 500, height: 300))

        doc.setCropRect(CGRect(x: -50, y: 10, width: 2000, height: 100))
        #expect(doc.effectiveCropRect(imageSize: fullSize) == CGRect(x: 0, y: 10, width: 1000, height: 100))
    }

    @Test func `Solid redaction supports handles, resize, conversion with blur, and safe blur floor`() throws {
        #expect((StrokeStyle.blurRadiusPresets.first ?? 0) >= 4.0)
        #expect(StrokeStyle.blurRadiusPresets[2] >= 10.0)

        let redact = AnnotationItem.redact(rect: CGRect(x: 20, y: 30, width: 120, height: 30))
        #expect(redact.isRedact)
        #expect(redact.isBlurOrRedact)
        #expect(redact.hitTest(CGPoint(x: 60, y: 45)))
        #expect(redact.handles().count == 4)

        let resized = redact.resized(handle: .topRight, to: CGPoint(x: 200, y: 90))
        #expect(resized.boundingBox == CGRect(x: 20, y: 30, width: 180, height: 60))

        let asBlur = resized.withBlurRadius(22.0)
        #expect(asBlur.isBlur)
        let backToSolid = asBlur.asSolidRedact()
        #expect(backToSolid.isRedact)

        let ctx = try #require(
            CGContext(
                data: nil,
                width: 240,
                height: 120,
                bitsPerComponent: 8,
                bytesPerRow: 240 * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        AnnotationRenderer.drawVectorItems([backToSolid], in: ctx)
        #expect(ctx.makeImage() != nil)
    }
}
