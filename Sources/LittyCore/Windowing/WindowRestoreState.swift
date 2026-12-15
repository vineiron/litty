import CoreGraphics
import Foundation

/// Per-window memory that preserves a window's true original un-tiled floating frame
/// across sequences of Litty directional snaps and Fill/Restore toggles.
///
/// Behavior:
/// - First snap (`Left`, `Right`, quarter, or `Fill`) records `originalFloatingFrame`.
/// - Subsequent snaps (`Left -> Top-Right -> Fill`) preserve that original floating frame.
/// - `toggleFill` when already filled restores `originalFloatingFrame`.
/// - If the user manually drags/resizes the window away from Litty's last tiled rect,
///   `originalFloatingFrame` automatically updates to the new manual floating frame.
public struct WindowRestoreEntry: Sendable, Equatable {
    public var originalFloatingFrame: CGRect
    public var lastTiledFrame: CGRect?

    public init(originalFloatingFrame: CGRect, lastTiledFrame: CGRect? = nil) {
        self.originalFloatingFrame = originalFloatingFrame
        self.lastTiledFrame = lastTiledFrame
    }
}

public enum WindowRestorePlanner {
    /// Resolves the target Cocoa frame and updated restore entry for a window action.
    public static func resolve(
        action: WindowAction,
        currentCocoaFrame: CGRect,
        visibleFrame: CGRect,
        existingEntry: WindowRestoreEntry?,
        tolerance: CGFloat = 8.0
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
            let matchesLastTile = currentEntry.lastTiledFrame.map {
                WindowGeometry.isApproximatelyEqual(currentCocoaFrame, $0, tolerance: tolerance)
            } ?? false

            if !matchesLastTile && !isCurrentlyFull {
                entry = WindowRestoreEntry(originalFloatingFrame: currentCocoaFrame, lastTiledFrame: nil)
            }
        } else if !isCurrentlyFull {
            entry = WindowRestoreEntry(originalFloatingFrame: currentCocoaFrame, lastTiledFrame: nil)
        }

        // Step 2: Compute target frame while preserving originalFloatingFrame across tiled states.
        if action == .toggleFill {
            if isCurrentlyFull, let saved = entry {
                return (saved.originalFloatingFrame, nil)
            } else {
                if var active = entry {
                    active.lastTiledFrame = fullFrame
                    return (fullFrame, active)
                } else {
                    return (fullFrame, nil)
                }
            }
        }

        let target = WindowGeometry.targetCocoaFrame(for: action, visibleFrame: visibleFrame)
        if var active = entry {
            active.lastTiledFrame = target
            return (target, active)
        } else {
            return (target, WindowRestoreEntry(originalFloatingFrame: currentCocoaFrame, lastTiledFrame: target))
        }
    }
}
