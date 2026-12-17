import CoreGraphics
import Foundation

public struct WindowRestoreEntry: Sendable, Equatable {
    public var originalFloatingFrame: CGRect
    public var lastRequestedTileFrame: CGRect?
    public var lastActualTileFrame: CGRect?

    public init(
        originalFloatingFrame: CGRect,
        lastRequestedTileFrame: CGRect? = nil,
        lastActualTileFrame: CGRect? = nil
    ) {
        self.originalFloatingFrame = originalFloatingFrame
        self.lastRequestedTileFrame = lastRequestedTileFrame
        self.lastActualTileFrame = lastActualTileFrame
    }
}

public enum WindowRestorePlanner {
    public static func resolve(
        action: WindowAction,
        currentCocoaFrame: CGRect,
        visibleFrame: CGRect,
        existingEntry: WindowRestoreEntry?,
        tolerance: CGFloat = 10.0
    ) -> (targetCocoaFrame: CGRect, updatedEntry: WindowRestoreEntry?) {
        let fullFrame = WindowGeometry.targetCocoaFrame(for: .toggleFill, visibleFrame: visibleFrame)
        let isCurrentlyFull = WindowGeometry.isApproximatelyEqual(
            currentCocoaFrame,
            fullFrame,
            tolerance: tolerance
        )

        var entry = existingEntry
        if let currentEntry = entry {
            let matchesLastTile = matchesTrackedTile(
                currentCocoaFrame,
                entry: currentEntry,
                visibleFrame: visibleFrame,
                tolerance: tolerance
            )

            if !matchesLastTile && !isCurrentlyFull {
                entry = WindowRestoreEntry(originalFloatingFrame: currentCocoaFrame)
            }
        } else if !isCurrentlyFull {
            entry = WindowRestoreEntry(originalFloatingFrame: currentCocoaFrame)
        }

        if action == .toggleFill {
            if isCurrentlyFull {
                if let saved = entry {
                    return (saved.originalFloatingFrame, nil)
                } else {
                    let centered = WindowGeometry.defaultCenteredFloatingFrame(in: visibleFrame)
                    return (centered, nil)
                }
            } else {
                if var active = entry {
                    active.lastRequestedTileFrame = fullFrame
                    active.lastActualTileFrame = nil
                    return (fullFrame, active)
                } else {
                    return (fullFrame, nil)
                }
            }
        }

        let resolvedAction = resolveCycledAction(
            for: action,
            currentCocoaFrame: currentCocoaFrame,
            visibleFrame: visibleFrame,
            tolerance: tolerance
        )
        let target = WindowGeometry.targetCocoaFrame(for: resolvedAction, visibleFrame: visibleFrame)
        if var active = entry {
            active.lastRequestedTileFrame = target
            active.lastActualTileFrame = nil
            return (target, active)
        } else {
            return (
                target,
                WindowRestoreEntry(
                    originalFloatingFrame: currentCocoaFrame,
                    lastRequestedTileFrame: target,
                    lastActualTileFrame: nil
                )
            )
        }
    }

    private static func resolveCycledAction(
        for action: WindowAction,
        currentCocoaFrame: CGRect,
        visibleFrame: CGRect,
        tolerance: CGFloat
    ) -> WindowAction {
        switch action {
        case .leftHalf:
            let half = WindowGeometry.targetCocoaFrame(for: .leftHalf, visibleFrame: visibleFrame)
            let twoThirds = WindowGeometry.targetCocoaFrame(for: .leftTwoThirds, visibleFrame: visibleFrame)
            let oneThird = WindowGeometry.targetCocoaFrame(for: .leftOneThird, visibleFrame: visibleFrame)
            if WindowGeometry.isApproximatelyEqual(currentCocoaFrame, half, tolerance: tolerance) {
                return .leftTwoThirds
            }
            if WindowGeometry.isApproximatelyEqual(currentCocoaFrame, twoThirds, tolerance: tolerance) {
                return .leftOneThird
            }
            if WindowGeometry.isApproximatelyEqual(currentCocoaFrame, oneThird, tolerance: tolerance) {
                return .leftHalf
            }
            return .leftHalf

        case .rightHalf:
            let half = WindowGeometry.targetCocoaFrame(for: .rightHalf, visibleFrame: visibleFrame)
            let twoThirds = WindowGeometry.targetCocoaFrame(for: .rightTwoThirds, visibleFrame: visibleFrame)
            let oneThird = WindowGeometry.targetCocoaFrame(for: .rightOneThird, visibleFrame: visibleFrame)
            if WindowGeometry.isApproximatelyEqual(currentCocoaFrame, half, tolerance: tolerance) {
                return .rightTwoThirds
            }
            if WindowGeometry.isApproximatelyEqual(currentCocoaFrame, twoThirds, tolerance: tolerance) {
                return .rightOneThird
            }
            if WindowGeometry.isApproximatelyEqual(currentCocoaFrame, oneThird, tolerance: tolerance) {
                return .rightHalf
            }
            return .rightHalf

        default:
            return action
        }
    }

    private static func matchesTrackedTile(
        _ current: CGRect,
        entry: WindowRestoreEntry,
        visibleFrame: CGRect,
        tolerance: CGFloat
    ) -> Bool {
        if let actual = entry.lastActualTileFrame,
           WindowGeometry.isApproximatelyEqual(current, actual, tolerance: tolerance)
        {
            return true
        }
        if let requested = entry.lastRequestedTileFrame {
            if WindowGeometry.isApproximatelyEqual(current, requested, tolerance: tolerance) {
                return true
            }
            let sameLeft = abs(current.minX - requested.minX) <= tolerance
            let sameRight = abs(current.maxX - requested.maxX) <= tolerance
            let sameBottom = abs(current.minY - requested.minY) <= tolerance
            let sameTop = abs(current.maxY - requested.maxY) <= tolerance
            let clampedWidth = current.width + tolerance >= requested.width && current.width <= visibleFrame.width + tolerance
            let clampedHeight = current.height + tolerance >= requested.height && current.height <= visibleFrame.height + tolerance

            if (sameLeft || sameRight) && (sameBottom || sameTop) && clampedWidth && clampedHeight {
                return true
            }
        }
        return false
    }
}
