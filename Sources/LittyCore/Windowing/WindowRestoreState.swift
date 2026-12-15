import CoreGraphics
import Foundation

/// Per-window memory that preserves a window's true original un-tiled floating frame
/// across sequences of Litty directional snaps and Fill/Restore toggles.
///
/// Handles apps with minimum width/height constraints (e.g. trading apps, Electron, IDEs)
/// whose actual frame after snapping is larger than the requested half/quarter rect.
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
    /// Resolves the target Cocoa frame and updated restore entry for a window action.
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

        // Step 1: Detect whether the user manually moved/resized the window since Litty last snapped it.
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

        // Step 2: Compute target frame while preserving originalFloatingFrame across tiled states.
        if action == .toggleFill {
            if isCurrentlyFull {
                if let saved = entry {
                    return (saved.originalFloatingFrame, nil)
                } else {
                    // Window opened already filled with no prior floating history -> un-fill to centered 75% frame.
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

        let target = WindowGeometry.targetCocoaFrame(for: action, visibleFrame: visibleFrame)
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
            // Min-size clamping check: app couldn't shrink as small as requested half/quarter,
            // so macOS clamped width/height upward while keeping the snapped edges aligned.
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
