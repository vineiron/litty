import Foundation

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
            holdStartTime = nil
            return
        }

        if holdStartTime == nil && !isAutoRepeat {
            holdStartTime = timestamp
        } else if holdStartTime == nil {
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
