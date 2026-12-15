import CoreGraphics
import Foundation

/// Pure multi-monitor coordinate & frame math for macOS window tiling.
/// Cocoa coordinates: origin at bottom-left of primary screen, Y increases upward.
/// Accessibility (AX) coordinates: origin at top-left of primary screen, Y increases downward.
public enum WindowGeometry {
    /// Computes the target Cocoa frame inside `visibleFrame` (which excludes Menu Bar & Dock).
    /// Rounds to integer points and distributes remainder pixels cleanly so halves/quarters meet flush.
    public static func targetCocoaFrame(for action: WindowAction, visibleFrame: CGRect) -> CGRect {
        let minX = visibleFrame.origin.x.rounded(.down)
        let minY = visibleFrame.origin.y.rounded(.down)
        let totalW = visibleFrame.size.width.rounded(.down)
        let totalH = visibleFrame.size.height.rounded(.down)

        let leftW = (totalW / 2.0).rounded(.down)
        let rightW = totalW - leftW
        let bottomH = (totalH / 2.0).rounded(.down)
        let topH = totalH - bottomH

        return switch action {
        case .toggleFill:
            CGRect(x: minX, y: minY, width: totalW, height: totalH)
        case .leftHalf:
            CGRect(x: minX, y: minY, width: leftW, height: totalH)
        case .rightHalf:
            CGRect(x: minX + leftW, y: minY, width: rightW, height: totalH)
        case .topHalf:
            CGRect(x: minX, y: minY + bottomH, width: totalW, height: topH)
        case .bottomHalf:
            CGRect(x: minX, y: minY, width: totalW, height: bottomH)
        case .topLeftQuarter:
            CGRect(x: minX, y: minY + bottomH, width: leftW, height: topH)
        case .topRightQuarter:
            CGRect(x: minX + leftW, y: minY + bottomH, width: rightW, height: topH)
        case .bottomLeftQuarter:
            CGRect(x: minX, y: minY, width: leftW, height: bottomH)
        case .bottomRightQuarter:
            CGRect(x: minX + leftW, y: minY, width: rightW, height: bottomH)
        }
    }

    /// Fallback floating frame (75% × 75%, centered) used when toggling un-fill on a window
    /// that opened already maximized and has no previously recorded floating frame.
    public static func defaultCenteredFloatingFrame(in visibleFrame: CGRect) -> CGRect {
        let w = (visibleFrame.width * 0.75).rounded(.down)
        let h = (visibleFrame.height * 0.75).rounded(.down)
        let x = (visibleFrame.origin.x + (visibleFrame.width - w) / 2.0).rounded(.down)
        let y = (visibleFrame.origin.y + (visibleFrame.height - h) / 2.0).rounded(.down)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    /// Converts a Cocoa bottom-left rect to an Accessibility top-left rect.
    public static func cocoaToAX(_ cocoaRect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(
            x: cocoaRect.origin.x,
            y: primaryScreenHeight - (cocoaRect.origin.y + cocoaRect.size.height),
            width: cocoaRect.size.width,
            height: cocoaRect.size.height
        )
    }

    /// Converts an Accessibility top-left rect back to a Cocoa bottom-left rect.
    public static func axToCocoa(_ axRect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(
            x: axRect.origin.x,
            y: primaryScreenHeight - (axRect.origin.y + axRect.size.height),
            width: axRect.size.width,
            height: axRect.size.height
        )
    }

    /// Compares two window frames within a point tolerance (accommodates grid-snapping terminals).
    public static func isApproximatelyEqual(_ lhs: CGRect, _ rhs: CGRect, tolerance: CGFloat = 8.0) -> Bool {
        abs(lhs.origin.x - rhs.origin.x) <= tolerance &&
        abs(lhs.origin.y - rhs.origin.y) <= tolerance &&
        abs(lhs.size.width - rhs.size.width) <= tolerance &&
        abs(lhs.size.height - rhs.size.height) <= tolerance
    }

    /// Selects the screen index that best owns `windowCocoaRect`.
    /// Prefers the screen containing the window's center; falls back to largest overlap area.
    public static func selectScreenIndex(
        forCocoaWindow windowRect: CGRect,
        screenFrames: [CGRect]
    ) -> Int {
        guard !screenFrames.isEmpty else { return 0 }

        let center = CGPoint(x: windowRect.midX, y: windowRect.midY)
        if let containingIndex = screenFrames.firstIndex(where: { $0.contains(center) }) {
            return containingIndex
        }

        var bestIndex = 0
        var bestArea: CGFloat = -1
        for (index, frame) in screenFrames.enumerated() {
            let intersection = windowRect.intersection(frame)
            let area = intersection.isNull ? 0 : (intersection.width * intersection.height)
            if area > bestArea {
                bestArea = area
                bestIndex = index
            }
        }
        return bestIndex
    }
}
