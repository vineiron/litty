import Foundation

public enum WindowAction: String, Sendable, Equatable, CaseIterable {
    case leftHalf
    case rightHalf
    case leftTwoThirds
    case leftOneThird
    case rightTwoThirds
    case rightOneThird
    case topHalf
    case bottomHalf
    case topLeftQuarter
    case topRightQuarter
    case bottomLeftQuarter
    case bottomRightQuarter
    case center
    case toggleFill
    case nextDisplay
    case previousDisplay

    public var displayName: String {
        switch self {
        case .leftHalf: "Left Half"
        case .rightHalf: "Right Half"
        case .leftTwoThirds: "Left Two-Thirds"
        case .leftOneThird: "Left One-Third"
        case .rightTwoThirds: "Right Two-Thirds"
        case .rightOneThird: "Right One-Third"
        case .topHalf: "Top Half"
        case .bottomHalf: "Bottom Half"
        case .topLeftQuarter: "Top-Left Quarter"
        case .topRightQuarter: "Top-Right Quarter"
        case .bottomLeftQuarter: "Bottom-Left Quarter"
        case .bottomRightQuarter: "Bottom-Right Quarter"
        case .center: "Center"
        case .toggleFill: "Fill / Restore"
        case .nextDisplay: "Next Display"
        case .previousDisplay: "Previous Display"
        }
    }
}
