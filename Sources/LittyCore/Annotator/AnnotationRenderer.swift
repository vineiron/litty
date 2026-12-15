import CoreGraphics
import Foundation

/// Shared CoreGraphics vector renderer used by BOTH the live AnnotatorCanvasView
/// AND the full-resolution Retina PNG exporter (zero WYSIWYG drift!).
public enum AnnotationRenderer {
    /// Renders all vector items (`line`, `arrow`, `freehand`) into `context`.
    /// Assumes `context` is already mapped to image pixel coordinates (bottom-left origin).
    /// Blur regions are handled separately by the Metal-backed Core Image pass.
    public static func drawVectorItems(
        _ items: [AnnotationItem],
        in context: CGContext,
        scaleMultiplier: CGFloat = 1.0
    ) {
        for item in items {
            drawVectorItem(item, in: context, scaleMultiplier: scaleMultiplier)
        }
    }

    public static func drawVectorItem(
        _ item: AnnotationItem,
        in context: CGContext,
        scaleMultiplier: CGFloat = 1.0
    ) {
        context.saveGState()
        defer { context.restoreGState() }

        context.setLineCap(.round)
        context.setLineJoin(.round)

        switch item {
        case .blur:
            break

        case let .line(start, end, style):
            context.setStrokeColor(style.color.cgColor)
            context.setLineWidth(style.lineWidth * scaleMultiplier)
            context.move(to: start)
            context.addLine(to: end)
            context.strokePath()

        case let .rectangle(rect, style):
            let std = rect.standardized
            guard std.width >= 1, std.height >= 1 else { return }
            context.setStrokeColor(style.color.cgColor)
            context.setLineWidth(style.lineWidth * scaleMultiplier)
            let cornerRadius = min(4.0 * scaleMultiplier, min(std.width, std.height) * 0.2)
            let path = CGPath(roundedRect: std, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
            context.addPath(path)
            context.strokePath()

        case let .arrow(start, end, style):
            let width = style.lineWidth * scaleMultiplier
            let dx = end.x - start.x
            let dy = end.y - start.y
            let length = hypot(dx, dy)
            guard length > 0.5 else { return }

            let headLength = max(12.0 * scaleMultiplier, width * 3.8)
            let clampedHead = min(headLength, length * 0.65)
            let headAngle: CGFloat = .pi / 6.5 // ~27.7 degrees for crisp modern arrowhead
            let angle = atan2(dy, dx)

            // Stop shaft slightly short of tip so the round line cap never pokes past the point.
            let shaftEnd = CGPoint(
                x: end.x - cos(angle) * (clampedHead * 0.55),
                y: end.y - sin(angle) * (clampedHead * 0.55)
            )

            context.setStrokeColor(style.color.cgColor)
            context.setLineWidth(width)
            context.move(to: start)
            context.addLine(to: shaftEnd)
            context.strokePath()

            // Filled crisp triangular arrowhead
            let leftWing = CGPoint(
                x: end.x - clampedHead * cos(angle - headAngle),
                y: end.y - clampedHead * sin(angle - headAngle)
            )
            let rightWing = CGPoint(
                x: end.x - clampedHead * cos(angle + headAngle),
                y: end.y - clampedHead * sin(angle + headAngle)
            )

            context.setFillColor(style.color.cgColor)
            context.move(to: end)
            context.addLine(to: leftWing)
            context.addLine(to: rightWing)
            context.closePath()
            context.fillPath()

        case let .freehand(points, style):
            guard let first = points.first else { return }
            let width = style.lineWidth * scaleMultiplier

            if points.count == 1 {
                context.setFillColor(style.color.cgColor)
                let r = width / 2.0
                context.fillEllipse(in: CGRect(x: first.x - r, y: first.y - r, width: width, height: width))
                return
            }

            context.setStrokeColor(style.color.cgColor)
            context.setLineWidth(width)
            context.move(to: first)

            if points.count == 2 {
                context.addLine(to: points[1])
            } else {
                // Quadratic midpoint smoothing for natural ink feel with minimal point count.
                for i in 1..<(points.count - 1) {
                    let mid = CGPoint(
                        x: (points[i].x + points[i + 1].x) * 0.5,
                        y: (points[i].y + points[i + 1].y) * 0.5
                    )
                    context.addQuadCurve(to: mid, control: points[i])
                }
                if let last = points.last {
                    context.addLine(to: last)
                }
            }
            context.strokePath()
        }
    }

    /// Computes a normalized non-negative rect from two arbitrary drag points.
    public static func normalizedRect(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        )
    }
}
