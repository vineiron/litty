import Foundation

/// Pure state machine tracking the deliberate hold-to-unlock gesture (`Esc` held alone for 2.5s)
/// while Physical Clean Mode is active.
///
/// Designed so wiping across the keyboard with a microfiber cloth can never accidentally unlock:
/// - Requires `Esc` (`keyCode == 53`) with no stray modifiers held.
/// - Pressing any other key, touching a modifier, or releasing `Esc` immediately cancels the hold.
public struct CleanModeUnlockMachine: Sendable, Equatable {
    public static let escapeKeyCode: UInt16 = 53

    public let requiredModifiers: KeyModifiers
    public let requiredKeyCode: UInt16
    public let holdDurationSeconds: TimeInterval

    private var holdStartTime: TimeInterval?

    public init(
        requiredModifiers: KeyModifiers = [],
        requiredKeyCode: UInt16 = Self.escapeKeyCode,
        holdDurationSeconds: TimeInterval = 2.5
    ) {
        self.requiredModifiers = requiredModifiers
        self.requiredKeyCode = requiredKeyCode
        self.holdDurationSeconds = holdDurationSeconds
    }

    public var isHolding: Bool {
        holdStartTime != nil
    }

    public mutating func reset() {
        holdStartTime = nil
    }

    public mutating func handleKeyDown(
        keyCode: UInt16,
        modifiers: KeyModifiers,
        isAutoRepeat: Bool,
        timestamp: TimeInterval
    ) {
        guard keyCode == requiredKeyCode, modifiers == requiredModifiers else {
            // Any extra key or wrong modifier (e.g. cleaning cloth) cancels hold immediately.
            holdStartTime = nil
            return
        }

        if holdStartTime == nil && !isAutoRepeat {
            holdStartTime = timestamp
        } else if holdStartTime == nil {
            // Edge case: user was already holding the combo when Clean Mode started.
            holdStartTime = timestamp
        }
    }

    public mutating func handleKeyUp(keyCode: UInt16) {
        if keyCode == requiredKeyCode {
            holdStartTime = nil
        }
    }

    public mutating func handleFlagsChanged(modifiers: KeyModifiers) {
        if modifiers != requiredModifiers {
            holdStartTime = nil
        }
    }

    /// Returns unlock progress in `0.0 ... 1.0`. Unlocks when progress reaches `1.0`.
    public func progress(at timestamp: TimeInterval) -> Double {
        guard let start = holdStartTime, holdDurationSeconds > 0 else {
            return 0.0
        }
        let elapsed = max(0.0, timestamp - start)
        return min(1.0, elapsed / holdDurationSeconds)
    }

    public func shouldUnlock(at timestamp: TimeInterval) -> Bool {
        progress(at: timestamp) >= 1.0
    }
}
