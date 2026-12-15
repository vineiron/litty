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

        // Undo then append new item clears redo branch cleanly
        let didUndo2 = doc.undo()
        #expect(didUndo2)
        doc.append(arrow)
        #expect(doc.items == [line, arrow])
        #expect(!doc.canRedo)
    }

    @Test func `Normalized rect handles reversed drag directions`() {
        let rect = AnnotationRenderer.normalizedRect(
            from: CGPoint(x: 200, y: 150),
            to: CGPoint(x: 50, y: 20)
        )
        #expect(rect == CGRect(x: 50, y: 20, width: 150, height: 130))
    }

    @Test func `CoreGraphics renderer draws all vector shapes onto an offscreen bitmap`() throws {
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
            .freehand(points: [CGPoint(x: 10, y: 180), CGPoint(x: 50, y: 140), CGPoint(x: 100, y: 190)], style: StrokeStyle(color: .green, lineWidth: 3)),
        ]

        AnnotationRenderer.drawVectorItems(items, in: ctx)
        let image = try #require(ctx.makeImage())
        #expect(image.width == width)
        #expect(image.height == height)
    }
}
