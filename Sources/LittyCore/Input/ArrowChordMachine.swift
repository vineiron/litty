import Foundation

/// Logical modifier flags stripped of hardware noise (CapsLock, NumericPad, Fn).
public struct KeyModifiers: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let control = KeyModifiers(rawValue: 1 << 0)
    public static let option = KeyModifiers(rawValue: 1 << 1)
    public static let shift = KeyModifiers(rawValue: 1 << 2)
    public static let command = KeyModifiers(rawValue: 1 << 3)

    public static let tilingDefault: KeyModifiers = [.control, .option]
}

/// Physical macOS virtual key codes for tiling navigation.
public enum ArrowDirection: UInt16, Hashable, Sendable {
    case left = 123
    case right = 124
    case down = 125
    case up = 126

    public var isHorizontal: Bool {
        self == .left || self == .right
    }

    public var isVertical: Bool {
        self == .up || self == .down
    }

    public var halfAction: WindowAction {
        switch self {
        case .left: .leftHalf
        case .right: .rightHalf
        case .up: .topHalf
        case .down: .bottomHalf
        }
    }

    public func combinedQuarter(with other: ArrowDirection) -> WindowAction? {
        switch (self, other) {
        case (.up, .left), (.left, .up): .topLeftQuarter
        case (.up, .right), (.right, .up): .topRightQuarter
        case (.down, .left), (.left, .down): .bottomLeftQuarter
        case (.down, .right), (.right, .down): .bottomRightQuarter
        default: nil
        }
    }
}

/// Pure state machine resolving Ctrl+Opt halves, simultaneous/chained two-arrow quarters,
/// and Ctrl+Opt+Enter fill/restore toggles.
public struct ArrowChordMachine: Sendable {
    public static let returnKeyCode: UInt16 = 36
    public static let enterKeypadKeyCode: UInt16 = 76

    public let requiredModifiers: KeyModifiers
    public let chordWindowSeconds: TimeInterval

    private var heldArrows: Set<ArrowDirection> = []
    private var lastArrowPress: (direction: ArrowDirection, timestamp: TimeInterval)?

    public init(
        requiredModifiers: KeyModifiers = .tilingDefault,
        chordWindowSeconds: TimeInterval = 0.30
    ) {
        self.requiredModifiers = requiredModifiers
        self.chordWindowSeconds = chordWindowSeconds
    }

    public mutating func reset() {
        heldArrows.removeAll()
        lastArrowPress = nil
    }

    /// Call whenever modifier flags change. Clears pending chord state as soon as required modifiers release.
    public mutating func handleFlagsChanged(modifiers: KeyModifiers) {
        if modifiers != requiredModifiers {
            reset()
        }
    }

    /// Call on keyUp to release tracked arrow keys.
    public mutating func handleKeyUp(keyCode: UInt16) {
        if let direction = ArrowDirection(rawValue: keyCode) {
            heldArrows.remove(direction)
        }
    }

    /// Call on keyDown. Returns a `WindowAction` if the keystroke should be consumed and executed.
    public mutating func handleKeyDown(
        keyCode: UInt16,
        modifiers: KeyModifiers,
        isAutoRepeat: Bool,
        timestamp: TimeInterval
    ) -> WindowAction? {
        guard modifiers == requiredModifiers else {
            return nil
        }

        // Consume repeats of already-matched tiling keys without re-triggering AX writes.
        if isAutoRepeat {
            if ArrowDirection(rawValue: keyCode) != nil ||
                keyCode == Self.returnKeyCode ||
                keyCode == Self.enterKeypadKeyCode
            {
                return nil
            }
            return nil
        }

        if keyCode == Self.returnKeyCode || keyCode == Self.enterKeypadKeyCode {
            lastArrowPress = nil
            return .toggleFill
        }

        guard let direction = ArrowDirection(rawValue: keyCode) else {
            return nil
        }

        // 1. Simultaneous chord: another orthogonal arrow is already physically held down.
        if let orthogonalHeld = heldArrows.first(where: { $0.combinedQuarter(with: direction) != nil }),
           let quarter = orthogonalHeld.combinedQuarter(with: direction)
        {
            heldArrows.insert(direction)
            lastArrowPress = nil
            return quarter
        }

        // 2. Quick sequential chord: user tapped Up then Right within chordWindowSeconds while holding Ctrl+Opt.
        if let recent = lastArrowPress,
           (timestamp - recent.timestamp) <= chordWindowSeconds,
           let quarter = recent.direction.combinedQuarter(with: direction)
        {
            heldArrows.insert(direction)
            lastArrowPress = nil
            return quarter
        }

        // 3. Single arrow press -> snap to half and record timestamp in case a second arrow follows.
        heldArrows.insert(direction)
        lastArrowPress = (direction, timestamp)
        return direction.halfAction
    }

    /// Returns true if a keyDown/keyUp event belongs to an active tiling binding (so repeats can be swallowed cleanly).
    public func shouldConsumeRepeat(keyCode: UInt16, modifiers: KeyModifiers) -> Bool {
        guard modifiers == requiredModifiers else { return false }
        return ArrowDirection(rawValue: keyCode) != nil ||
            keyCode == Self.returnKeyCode ||
            keyCode == Self.enterKeypadKeyCode
    }
}
