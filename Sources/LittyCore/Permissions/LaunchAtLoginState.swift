import Foundation

public enum LaunchAtLoginServiceStatus: Sendable, Equatable {
    case notRegistered
    case enabled
    case requiresApproval
    case notFound
}

public enum LaunchAtLoginHintTone: Sendable, Equatable {
    case caution
    case danger
}

public struct LaunchAtLoginPresentation: Sendable, Equatable {
    public static let approvalMessage = "Approve in System Settings -> Login Items"

    public let isSwitchOn: Bool
    public let hintMessage: String?
    public let hintTone: LaunchAtLoginHintTone?

    public init(
        isSwitchOn: Bool,
        hintMessage: String?,
        hintTone: LaunchAtLoginHintTone?
    ) {
        self.isSwitchOn = isSwitchOn
        self.hintMessage = hintMessage
        self.hintTone = hintTone
    }

    public static func resolve(
        status: LaunchAtLoginServiceStatus,
        actionError: String? = nil
    ) -> LaunchAtLoginPresentation {
        let trimmedError = actionError?.trimmingCharacters(in: .whitespacesAndNewlines)
        let nonEmptyError = (trimmedError?.isEmpty == false) ? trimmedError : nil

        switch status {
        case .enabled:
            if let nonEmptyError {
                return LaunchAtLoginPresentation(
                    isSwitchOn: true,
                    hintMessage: nonEmptyError,
                    hintTone: .danger
                )
            }
            return LaunchAtLoginPresentation(
                isSwitchOn: true,
                hintMessage: nil,
                hintTone: nil
            )
        case .requiresApproval:
            return LaunchAtLoginPresentation(
                isSwitchOn: false,
                hintMessage: approvalMessage,
                hintTone: .caution
            )
        case .notRegistered, .notFound:
            if let nonEmptyError {
                return LaunchAtLoginPresentation(
                    isSwitchOn: false,
                    hintMessage: nonEmptyError,
                    hintTone: .danger
                )
            }
            return LaunchAtLoginPresentation(
                isSwitchOn: false,
                hintMessage: nil,
                hintTone: nil
            )
        }
    }
}
