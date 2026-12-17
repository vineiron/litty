import Foundation

public struct KeyModifiers: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let control = KeyModifiers(rawValue: 1 << 0)
    public static let option = KeyModifiers(rawValue: 1 << 1)
    public static let shift = KeyModifiers(rawValue: 1 << 2)
    public static let command = KeyModifiers(rawValue: 1 << 3)

    public static let tilingDefault: KeyModifiers = [.control, .option]
}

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

public struct ArrowChordMachine: Sendable {
    public static let returnKeyCode: UInt16 = 36
    public static let enterKeypadKeyCode: UInt16 = 76
    public static let centerKeyCode: UInt16 = 8

    public var requiredModifiers: KeyModifiers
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

    public var displaySwitchModifiers: KeyModifiers {
        requiredModifiers.contains(.command)
            ? requiredModifiers.union(.shift)
            : requiredModifiers.union(.command)
    }

    public mutating func reset() {
        heldArrows.removeAll()
        lastArrowPress = nil
    }

    public mutating func handleFlagsChanged(modifiers: KeyModifiers) {
        if modifiers != requiredModifiers {
            reset()
        }
    }

    public mutating func handleKeyUp(keyCode: UInt16) {
        if let direction = ArrowDirection(rawValue: keyCode) {
            heldArrows.remove(direction)
        }
    }

    public mutating func handleKeyDown(
        keyCode: UInt16,
        modifiers: KeyModifiers,
        isAutoRepeat: Bool,
        timestamp: TimeInterval
    ) -> WindowAction? {
        if modifiers == displaySwitchModifiers {
            guard !isAutoRepeat else { return nil }
            switch ArrowDirection(rawValue: keyCode) {
            case .right:
                reset()
                return .nextDisplay
            case .left:
                reset()
                return .previousDisplay
            default:
                return nil
            }
        }

        guard modifiers == requiredModifiers else {
            return nil
        }

        if isAutoRepeat {
            if ArrowDirection(rawValue: keyCode) != nil ||
                keyCode == Self.returnKeyCode ||
                keyCode == Self.enterKeypadKeyCode ||
                keyCode == Self.centerKeyCode
            {
                return nil
            }
            return nil
        }

        if keyCode == Self.returnKeyCode || keyCode == Self.enterKeypadKeyCode {
            lastArrowPress = nil
            return .toggleFill
        }

        if keyCode == Self.centerKeyCode {
            lastArrowPress = nil
            return .center
        }

        guard let direction = ArrowDirection(rawValue: keyCode) else {
            return nil
        }

        if let orthogonalHeld = heldArrows.first(where: { $0.combinedQuarter(with: direction) != nil }),
           let quarter = orthogonalHeld.combinedQuarter(with: direction)
        {
            heldArrows.insert(direction)
            lastArrowPress = nil
            return quarter
        }

        if let recent = lastArrowPress,
           (timestamp - recent.timestamp) <= chordWindowSeconds,
           let quarter = recent.direction.combinedQuarter(with: direction)
        {
            heldArrows.insert(direction)
            lastArrowPress = nil
            return quarter
        }

        heldArrows.insert(direction)
        lastArrowPress = (direction, timestamp)
        return direction.halfAction
    }

    public func shouldConsumeRepeat(keyCode: UInt16, modifiers: KeyModifiers) -> Bool {
        if modifiers == displaySwitchModifiers {
            return keyCode == ArrowDirection.left.rawValue || keyCode == ArrowDirection.right.rawValue
        }
        guard modifiers == requiredModifiers else { return false }
        return ArrowDirection(rawValue: keyCode) != nil ||
            keyCode == Self.returnKeyCode ||
            keyCode == Self.enterKeypadKeyCode ||
            keyCode == Self.centerKeyCode
    }
}
