import Foundation

/// Supported window tiling actions triggered by Ctrl+Opt shortcuts.
public enum WindowAction: String, Sendable, Equatable, CaseIterable {
    case leftHalf
    case rightHalf
    case topHalf
    case bottomHalf
    case topLeftQuarter
    case topRightQuarter
    case bottomLeftQuarter
    case bottomRightQuarter
    case toggleFill

    public var displayName: String {
        switch self {
        case .leftHalf: "Left Half"
        case .rightHalf: "Right Half"
        case .topHalf: "Top Half"
        case .bottomHalf: "Bottom Half"
        case .topLeftQuarter: "Top-Left Quarter"
        case .topRightQuarter: "Top-Right Quarter"
        case .bottomLeftQuarter: "Bottom-Left Quarter"
        case .bottomRightQuarter: "Bottom-Right Quarter"
        case .toggleFill: "Fill / Restore"
        }
    }
}
