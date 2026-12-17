import CoreGraphics
import Foundation

public enum AnnotationTool: String, Sendable, Equatable, CaseIterable {
    case select
    case line
    case arrow
    case rectangle
    case freehand
    case blur
    case text
    case crop

    public var label: String {
        switch self {
        case .select: "Select"
        case .line: "Line"
        case .arrow: "Arrow"
        case .rectangle: "Rect"
        case .freehand: "Draw"
        case .blur: "Blur"
        case .text: "Text"
        case .crop: "Crop"
        }
    }

    public var shortcutLetter: String {
        switch self {
        case .select: "V"
        case .line: "L"
        case .arrow: "A"
        case .rectangle: "R"
        case .freehand: "D"
        case .blur: "B"
        case .text: "T"
        case .crop: "C"
        }
    }

    public var shortcutDigit: String {
        switch self {
        case .select: "1"
        case .line: "2"
        case .arrow: "3"
        case .rectangle: "4"
        case .freehand: "5"
        case .blur: "6"
        case .text: "7"
        case .crop: "8"
        }
    }

    public var toolbarTitle: String {
        "\(label) (\(shortcutLetter))"
    }
}

public struct AnnotationColor: Sendable, Equatable, Hashable {
    public let r: Double
    public let g: Double
    public let b: Double
    public let a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public var cgColor: CGColor {
        CGColor(red: r, green: g, blue: b, alpha: a)
    }

    public static let red = AnnotationColor(r: 0.96, g: 0.26, b: 0.24)
    public static let orange = AnnotationColor(r: 0.99, g: 0.58, b: 0.12)
    public static let yellow = AnnotationColor(r: 0.98, g: 0.82, b: 0.14)
    public static let green = AnnotationColor(r: 0.20, g: 0.78, b: 0.35)
    public static let blue = AnnotationColor(r: 0.14, g: 0.56, b: 0.99)
    public static let white = AnnotationColor(r: 0.98, g: 0.98, b: 0.99)
    public static let black = AnnotationColor(r: 0.10, g: 0.10, b: 0.12)

    public static let presets: [AnnotationColor] = [
        .red, .orange, .yellow, .green, .blue, .white, .black,
    ]
}

public struct StrokeStyle: Sendable, Equatable {
    public var color: AnnotationColor
    public var lineWidth: CGFloat

    public init(color: AnnotationColor = .red, lineWidth: CGFloat = 2.0) {
        self.color = color
        self.lineWidth = lineWidth
    }

    public static let weightPresets: [CGFloat] = [2.0, 3.5, 6.0, 10.0]
    public static let blurRadiusPresets: [CGFloat] = [4.0, 7.0, 11.0, 16.0]
    public static let fontSizePresets: [CGFloat] = [14.0, 18.0, 24.0, 34.0]
}

public enum AnnotationItem: Sendable, Equatable {
    case line(start: CGPoint, end: CGPoint, style: StrokeStyle)
    case arrow(start: CGPoint, end: CGPoint, style: StrokeStyle)
    case rectangle(rect: CGRect, style: StrokeStyle)
    case freehand(points: [CGPoint], style: StrokeStyle)
    case blur(rect: CGRect, radius: CGFloat)
    case redact(rect: CGRect)
    case text(origin: CGPoint, content: String, fontSize: CGFloat, color: AnnotationColor, size: CGSize)

    public var isBlur: Bool {
        if case .blur = self { return true }
        return false
    }

    public var isRedact: Bool {
        if case .redact = self { return true }
        return false
    }

    public var isBlurOrRedact: Bool {
        isBlur || isRedact
    }

    public var isText: Bool {
        if case .text = self { return true }
        return false
    }

    public var style: StrokeStyle? {
        switch self {
        case let .line(_, _, s), let .arrow(_, _, s), let .rectangle(_, s), let .freehand(_, s):
            s
        case .blur, .redact, .text:
            nil
        }
    }

    public var color: AnnotationColor? {
        switch self {
        case let .line(_, _, s), let .arrow(_, _, s), let .rectangle(_, s), let .freehand(_, s):
            s.color
        case let .text(_, _, _, c, _):
            c
        case .blur, .redact:
            nil
        }
    }

    public func withColor(_ color: AnnotationColor) -> AnnotationItem {
        switch self {
        case let .line(s, e, st):
            .line(start: s, end: e, style: StrokeStyle(color: color, lineWidth: st.lineWidth))
        case let .arrow(s, e, st):
            .arrow(start: s, end: e, style: StrokeStyle(color: color, lineWidth: st.lineWidth))
        case let .rectangle(r, st):
            .rectangle(rect: r, style: StrokeStyle(color: color, lineWidth: st.lineWidth))
        case let .freehand(pts, st):
            .freehand(points: pts, style: StrokeStyle(color: color, lineWidth: st.lineWidth))
        case let .text(origin, content, fontSize, _, size):
            .text(origin: origin, content: content, fontSize: fontSize, color: color, size: size)
        case .blur, .redact:
            self
        }
    }

    public func withLineWidth(_ width: CGFloat) -> AnnotationItem {
        switch self {
        case let .line(s, e, st):
            .line(start: s, end: e, style: StrokeStyle(color: st.color, lineWidth: width))
        case let .arrow(s, e, st):
            .arrow(start: s, end: e, style: StrokeStyle(color: st.color, lineWidth: width))
        case let .rectangle(r, st):
            .rectangle(rect: r, style: StrokeStyle(color: st.color, lineWidth: width))
        case let .freehand(pts, st):
            .freehand(points: pts, style: StrokeStyle(color: st.color, lineWidth: width))
        case .blur, .redact, .text:
            self
        }
    }

    public func withBlurRadius(_ radius: CGFloat) -> AnnotationItem {
        switch self {
        case let .blur(r, _):
            .blur(rect: r, radius: radius)
        case let .redact(r):
            .blur(rect: r, radius: radius)
        default:
            self
        }
    }

    public func asSolidRedact() -> AnnotationItem {
        switch self {
        case let .blur(r, _):
            .redact(rect: r)
        case .redact:
            self
        default:
            self
        }
    }

    public func withTextFontSize(_ fontSize: CGFloat, measuredSize: CGSize) -> AnnotationItem {
        switch self {
        case let .text(origin, content, _, color, oldSize):
            let topY = origin.y + oldSize.height
            let newOrigin = CGPoint(x: origin.x, y: topY - measuredSize.height)
            return .text(origin: newOrigin, content: content, fontSize: fontSize, color: color, size: measuredSize)
        default:
            return self
        }
    }

    public func withTextContent(_ content: String, measuredSize: CGSize) -> AnnotationItem {
        switch self {
        case let .text(origin, _, fontSize, color, oldSize):
            let topY = origin.y + oldSize.height
            let newOrigin = CGPoint(x: origin.x, y: topY - measuredSize.height)
            return .text(origin: newOrigin, content: content, fontSize: fontSize, color: color, size: measuredSize)
        default:
            return self
        }
    }

    public func translated(dx: CGFloat, dy: CGFloat) -> AnnotationItem {
        let shift: (CGPoint) -> CGPoint = { CGPoint(x: $0.x + dx, y: $0.y + dy) }
        return switch self {
        case let .line(s, e, st):
            .line(start: shift(s), end: shift(e), style: st)
        case let .arrow(s, e, st):
            .arrow(start: shift(s), end: shift(e), style: st)
        case let .rectangle(r, st):
            .rectangle(rect: r.offsetBy(dx: dx, dy: dy), style: st)
        case let .freehand(pts, st):
            .freehand(points: pts.map(shift), style: st)
        case let .blur(r, radius):
            .blur(rect: r.offsetBy(dx: dx, dy: dy), radius: radius)
        case let .redact(r):
            .redact(rect: r.offsetBy(dx: dx, dy: dy))
        case let .text(origin, content, fontSize, color, size):
            .text(origin: shift(origin), content: content, fontSize: fontSize, color: color, size: size)
        }
    }

    public enum Handle: Equatable, Sendable {
        case start
        case end
        case bottomLeft
        case bottomRight
        case topLeft
        case topRight
    }

    public func handles() -> [(handle: Handle, point: CGPoint)] {
        switch self {
        case let .line(s, e, _), let .arrow(s, e, _):
            return [(.start, s), (.end, e)]
        case let .rectangle(r, _), let .blur(r, _), let .redact(r):
            let std = r.standardized
            return [
                (.bottomLeft, CGPoint(x: std.minX, y: std.minY)),
                (.bottomRight, CGPoint(x: std.maxX, y: std.minY)),
                (.topLeft, CGPoint(x: std.minX, y: std.maxY)),
                (.topRight, CGPoint(x: std.maxX, y: std.maxY)),
            ]
        case .freehand:
            let box = boundingBox
            return [
                (.bottomLeft, CGPoint(x: box.minX, y: box.minY)),
                (.bottomRight, CGPoint(x: box.maxX, y: box.minY)),
                (.topLeft, CGPoint(x: box.minX, y: box.maxY)),
                (.topRight, CGPoint(x: box.maxX, y: box.maxY)),
            ]
        case .text:
            return []
        }
    }

    public func hitTestHandle(_ point: CGPoint, tolerance: CGFloat = 14.0) -> Handle? {
        for entry in handles() {
            if hypot(point.x - entry.point.x, point.y - entry.point.y) <= tolerance {
                return entry.handle
            }
        }
        return nil
    }

    public func resized(handle: Handle, to targetPoint: CGPoint) -> AnnotationItem {
        switch self {
        case let .line(s, e, st):
            switch handle {
            case .start: return .line(start: targetPoint, end: e, style: st)
            case .end: return .line(start: s, end: targetPoint, style: st)
            default: return self
            }

        case let .arrow(s, e, st):
            switch handle {
            case .start: return .arrow(start: targetPoint, end: e, style: st)
            case .end: return .arrow(start: s, end: targetPoint, style: st)
            default: return self
            }

        case let .rectangle(r, st):
            let newRect = Self.resizeRect(r.standardized, handle: handle, to: targetPoint)
            return .rectangle(rect: newRect, style: st)

        case let .blur(r, radius):
            let newRect = Self.resizeRect(r.standardized, handle: handle, to: targetPoint)
            return .blur(rect: newRect, radius: radius)

        case let .redact(r):
            let newRect = Self.resizeRect(r.standardized, handle: handle, to: targetPoint)
            return .redact(rect: newRect)

        case let .freehand(pts, st):
            let oldBox = boundingBox
            guard oldBox.width >= 1, oldBox.height >= 1 else { return self }
            let newBox = Self.resizeRect(oldBox, handle: handle, to: targetPoint)
            guard newBox.width >= 4, newBox.height >= 4 else { return self }
            let scaled = pts.map { pt -> CGPoint in
                let nx = (pt.x - oldBox.minX) / oldBox.width
                let ny = (pt.y - oldBox.minY) / oldBox.height
                return CGPoint(
                    x: newBox.minX + nx * newBox.width,
                    y: newBox.minY + ny * newBox.height
                )
            }
            return .freehand(points: scaled, style: st)
        case .text:
            return self
        }
    }

    private static func resizeRect(_ rect: CGRect, handle: Handle, to target: CGPoint) -> CGRect {
        let anchor: CGPoint = switch handle {
        case .bottomLeft: CGPoint(x: rect.maxX, y: rect.maxY)
        case .bottomRight: CGPoint(x: rect.minX, y: rect.maxY)
        case .topLeft: CGPoint(x: rect.maxX, y: rect.minY)
        case .topRight: CGPoint(x: rect.minX, y: rect.minY)
        case .start, .end: rect.origin
        }
        let minSize: CGFloat = 6.0
        let x = min(anchor.x, target.x)
        let y = min(anchor.y, target.y)
        let w = max(minSize, abs(target.x - anchor.x))
        let h = max(minSize, abs(target.y - anchor.y))
        return CGRect(x: x, y: y, width: w, height: h)
    }

    public var boundingBox: CGRect {
        switch self {
        case let .line(s, e, _), let .arrow(s, e, _):
            return CGRect(
                x: min(s.x, e.x),
                y: min(s.y, e.y),
                width: abs(e.x - s.x),
                height: abs(e.y - s.y)
            )
        case let .rectangle(r, _), let .blur(r, _), let .redact(r):
            return r.standardized
        case let .freehand(pts, _):
            guard let first = pts.first else { return .zero }
            var minX = first.x, maxX = first.x
            var minY = first.y, maxY = first.y
            for p in pts.dropFirst() {
                minX = min(minX, p.x)
                maxX = max(maxX, p.x)
                minY = min(minY, p.y)
                maxY = max(maxY, p.y)
            }
            return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        case let .text(origin, _, _, _, size):
            return CGRect(origin: origin, size: size)
        }
    }

    public func hitTest(_ point: CGPoint, tolerance: CGFloat = 14.0) -> Bool {
        switch self {
        case let .line(s, e, st), let .arrow(s, e, st):
            let hitRadius = max(tolerance, st.lineWidth * 1.5)
            return Self.distanceFromPoint(point, toSegmentStart: s, end: e) <= hitRadius

        case let .rectangle(r, st):
            let std = r.standardized
            let hitRadius = max(tolerance, st.lineWidth * 1.5)
            let outer = std.insetBy(dx: -hitRadius, dy: -hitRadius)
            guard outer.contains(point) else { return false }
            let inner = std.insetBy(dx: hitRadius, dy: hitRadius)
            if inner.width <= 0 || inner.height <= 0 {
                return true
            }
            return !inner.contains(point)

        case let .freehand(pts, st):
            guard !pts.isEmpty else { return false }
            let hitRadius = max(tolerance, st.lineWidth * 1.5)
            if pts.count == 1 {
                return hypot(point.x - pts[0].x, point.y - pts[0].y) <= hitRadius
            }
            for i in 0..<(pts.count - 1) {
                if Self.distanceFromPoint(point, toSegmentStart: pts[i], end: pts[i + 1]) <= hitRadius {
                    return true
                }
            }
            return false

        case let .blur(r, _), let .redact(r):
            return r.standardized.insetBy(dx: -4, dy: -4).contains(point)

        case let .text(origin, _, _, _, size):
            return CGRect(origin: origin, size: size).insetBy(dx: -6, dy: -6).contains(point)
        }
    }

    private static func distanceFromPoint(_ p: CGPoint, toSegmentStart a: CGPoint, end b: CGPoint) -> CGFloat {
        let abX = b.x - a.x
        let abY = b.y - a.y
        let lenSq = abX * abX + abY * abY
        if lenSq <= 0.0001 {
            return hypot(p.x - a.x, p.y - a.y)
        }
        let t = min(1.0, max(0.0, ((p.x - a.x) * abX + (p.y - a.y) * abY) / lenSq))
        let projX = a.x + t * abX
        let projY = a.y + t * abY
        return hypot(p.x - projX, p.y - projY)
    }
}
