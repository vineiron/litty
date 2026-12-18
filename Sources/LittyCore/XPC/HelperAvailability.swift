import Foundation
import Security

public enum HelperSigningDisposition: Sendable, Equatable {
    case signed(authority: String)
    case adHoc
    case unsignedOrUnknown

    public var canRunSMAppServiceDaemon: Bool {
        if case .signed = self {
            return true
        }
        return false
    }

    public static func assess(
        teamIdentifier: String?,
        certificateCommonName: String?,
        isAdHocFlagSet: Bool
    ) -> HelperSigningDisposition {
        if isAdHocFlagSet {
            return .adHoc
        }
        if let team = teamIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines), !team.isEmpty {
            return .signed(authority: team)
        }
        if let cn = certificateCommonName?.trimmingCharacters(in: .whitespacesAndNewlines), !cn.isEmpty {
            return .signed(authority: cn)
        }
        return .unsignedOrUnknown
    }

    public static func inspectCurrentProcess() -> HelperSigningDisposition {
        var selfCode: SecCode?
        guard SecCodeCopySelf(SecCSFlags(), &selfCode) == errSecSuccess, let code = selfCode else {
            return .unsignedOrUnknown
        }

        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, SecCSFlags(), &staticCode) == errSecSuccess,
              let sCode = staticCode
        else {
            return .unsignedOrUnknown
        }

        var infoCF: CFDictionary?
        let status = SecCodeCopySigningInformation(
            sCode,
            SecCSFlags(rawValue: kSecCSSigningInformation),
            &infoCF
        )
        guard status == errSecSuccess, let info = infoCF as? [String: Any] else {
            return .unsignedOrUnknown
        }

        let rawFlags = (info[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value ?? 0
        let isAdHoc = (rawFlags & SecCodeSignatureFlags.adhoc.rawValue) != 0
        let teamID = info[kSecCodeInfoTeamIdentifier as String] as? String

        var leafCommonName: String?
        if let certs = info[kSecCodeInfoCertificates as String] as? [SecCertificate],
           let leaf = certs.first
        {
            var cnRef: CFString?
            if SecCertificateCopyCommonName(leaf, &cnRef) == errSecSuccess {
                leafCommonName = cnRef as String?
            }
        }

        return assess(
            teamIdentifier: teamID,
            certificateCommonName: leafCommonName,
            isAdHocFlagSet: isAdHoc
        )
    }
}

public enum HelperRegistrationState: Sendable, Equatable {
    case notRegistered
    case requiresApproval
    case enabled
}

public enum HelperProbeOutcome: Sendable, Equatable {
    case unknown
    case verifying
    case reachable
    case unreachable(reason: String)
}

public enum HelperAvailability: Sendable, Equatable {
    case notInstalled
    case requiresApproval
    case signingRequired(isRegisteredInLoginItems: Bool)
    case verifying
    case ready
    case unreachable(reason: String)

    public var isInteractive: Bool {
        self == .ready
    }

    public var isRegisteredInLoginItems: Bool {
        switch self {
        case .ready, .verifying, .requiresApproval, .unreachable:
            true
        case let .signingRequired(isRegisteredInLoginItems):
            isRegisteredInLoginItems
        case .notInstalled:
            false
        }
    }

    public static func resolve(
        registration: HelperRegistrationState,
        signing: HelperSigningDisposition,
        probe: HelperProbeOutcome
    ) -> HelperAvailability {
        switch registration {
        case .notRegistered:
            return signing.canRunSMAppServiceDaemon
                ? .notInstalled
                : .signingRequired(isRegisteredInLoginItems: false)

        case .requiresApproval:
            return signing.canRunSMAppServiceDaemon
                ? .requiresApproval
                : .signingRequired(isRegisteredInLoginItems: true)

        case .enabled:
            switch probe {
            case .reachable:
                return .ready
            case .unknown, .verifying:
                return .verifying
            case let .unreachable(reason):
                if !signing.canRunSMAppServiceDaemon {
                    return .signingRequired(isRegisteredInLoginItems: true)
                }
                return .unreachable(reason: reason)
            }
        }
    }
}
