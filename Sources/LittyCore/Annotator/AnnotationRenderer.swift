import CoreGraphics
import CoreText
import Foundation

public enum AnnotationRenderer {
    public static func makeTextFont(fontSize: CGFloat, scaleMultiplier: CGFloat = 1.0) -> CTFont {
        let base = CTFontCreateUIFontForLanguage(.system, fontSize * scaleMultiplier, nil)
            ?? CTFontCreateWithName("HelveticaNeue-Medium" as CFString, fontSize * scaleMultiplier, nil)
        return CTFontCreateCopyWithSymbolicTraits(base, 0, nil, .boldTrait, .boldTrait) ?? base
    }

    public static func measureText(
        _ content: String,
        fontSize: CGFloat,
        scaleMultiplier: CGFloat = 1.0
    ) -> CGSize {
        let font = makeTextFont(fontSize: fontSize, scaleMultiplier: scaleMultiplier)
        let ascent = CTFontGetAscent(font)
        let descent = CTFontGetDescent(font)
        let leading = CTFontGetLeading(font)
        let lineHeight = ceil(ascent + descent + max(leading, fontSize * scaleMultiplier * 0.18))
        let padX = ceil(4.0 * scaleMultiplier)
        let padY = ceil(3.0 * scaleMultiplier)

        let rawLines = content.components(separatedBy: .newlines)
        let lines = rawLines.isEmpty ? [""] : rawLines
        var maxWidth: CGFloat = 16.0 * scaleMultiplier

        for line in lines {
            let attr = CFAttributedStringCreate(
                kCFAllocatorDefault,
                line as CFString,
                [kCTFontAttributeName: font] as CFDictionary
            )!
            let ctLine = CTLineCreateWithAttributedString(attr)
            let w = CGFloat(CTLineGetTypographicBounds(ctLine, nil, nil, nil))
            maxWidth = max(maxWidth, ceil(w))
        }

        let totalHeight = lineHeight * CGFloat(lines.count)
        return CGSize(width: maxWidth + padX * 2, height: totalHeight + padY * 2)
    }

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

        case let .redact(rect):
            let std = rect.standardized
            guard std.width >= 1, std.height >= 1 else { return }
            let cornerRadius = min(3.0 * scaleMultiplier, min(std.width, std.height) * 0.2)
            let path = CGPath(roundedRect: std, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
            context.setFillColor(CGColor(red: 0.04, green: 0.045, blue: 0.055, alpha: 1.0))
            context.addPath(path)
            context.fillPath()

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
            let headAngle: CGFloat = .pi / 6.5
            let angle = atan2(dy, dx)

            let shaftEnd = CGPoint(
                x: end.x - cos(angle) * (clampedHead * 0.55),
                y: end.y - sin(angle) * (clampedHead * 0.55)
            )

            context.setStrokeColor(style.color.cgColor)
            context.setLineWidth(width)
            context.move(to: start)
            context.addLine(to: shaftEnd)
            context.strokePath()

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

        case let .text(origin, content, fontSize, color, size):
            guard !content.isEmpty else { return }
            let font = makeTextFont(fontSize: fontSize, scaleMultiplier: scaleMultiplier)
            let ascent = CTFontGetAscent(font)
            let descent = CTFontGetDescent(font)
            let leading = CTFontGetLeading(font)
            let lineHeight = ceil(ascent + descent + max(leading, fontSize * scaleMultiplier * 0.18))
            let padX = ceil(4.0 * scaleMultiplier)
            let padY = ceil(3.0 * scaleMultiplier)

            let lines = content.components(separatedBy: .newlines)
            let shadowColor = CGColor(red: 0, green: 0, blue: 0, alpha: 0.42)
            context.setShadow(
                offset: CGSize(width: 0, height: -1.0 * scaleMultiplier),
                blur: 2.5 * scaleMultiplier,
                color: shadowColor
            )
            context.textMatrix = .identity

            let topY = origin.y + size.height - padY
            for (index, line) in lines.enumerated() {
                let attrs: [CFString: Any] = [
                    kCTFontAttributeName: font,
                    kCTForegroundColorAttributeName: color.cgColor,
                ]
                let attr = CFAttributedStringCreate(kCFAllocatorDefault, line as CFString, attrs as CFDictionary)!
                let ctLine = CTLineCreateWithAttributedString(attr)
                let baselineY = topY - ascent - CGFloat(index) * lineHeight
                context.textPosition = CGPoint(x: origin.x + padX, y: baselineY)
                CTLineDraw(ctLine, context)
            }
        }
    }

    public static func normalizedRect(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        )
    }
}
