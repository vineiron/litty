import CoreGraphics
import Foundation

public enum AnnotationTool: String, Sendable, Equatable, CaseIterable {
    case line
    case arrow
    case freehand
    case blur

    public var label: String {
        switch self {
        case .line: "Line"
        case .arrow: "Arrow"
        case .freehand: "Draw"
        case .blur: "Blur"
        }
    }

    public var shortcutDigit: String {
        switch self {
        case .line: "1"
        case .arrow: "2"
        case .freehand: "3"
        case .blur: "4"
        }
    }
}

/// Platform-independent RGBA color value type (0.0 ... 1.0).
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

    public init(color: AnnotationColor = .red, lineWidth: CGFloat = 3.5) {
        self.color = color
        self.lineWidth = lineWidth
    }

    public static let weightPresets: [CGFloat] = [2.0, 3.5, 6.0, 10.0]
}

/// All coordinates are stored in **image pixel space** (origin bottom-left, matching CGImage/CoreGraphics
/// drawing coordinates) so live preview and full-resolution Retina export share identical geometry.
public enum AnnotationItem: Sendable, Equatable {
    case line(start: CGPoint, end: CGPoint, style: StrokeStyle)
    case arrow(start: CGPoint, end: CGPoint, style: StrokeStyle)
    case freehand(points: [CGPoint], style: StrokeStyle)
    case blur(rect: CGRect, radius: CGFloat)

    public var isBlur: Bool {
        if case .blur = self { return true }
        return false
    }
}
