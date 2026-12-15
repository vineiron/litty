import Foundation
import LittyCore
import OSLog
import Security

/// Mach XPC server for `LittyHelper`.
/// Enforces caller code-signing identity via `NSXPCConnection.setCodeSigningRequirement(_:)`.
final class HelperServer: NSObject, NSXPCListenerDelegate, LittyHelperProtocol {
    private let logger = Logger(subsystem: "dev.litty.helper", category: "xpc")
    private let channel: LittyChannel
    private let watchdog: SafetyWatchdog
    private let listener: NSXPCListener
    private let clientRequirement: String?

    init(watchdog: SafetyWatchdog) {
        let identity = Self.inspectSelfCodeSigning()
        self.channel = identity.channel
        self.watchdog = watchdog
        self.listener = NSXPCListener(machServiceName: identity.channel.machServiceName)
        self.clientRequirement = identity.clientRequirement
        super.init()
        self.listener.delegate = self
    }

    func start() {
        logger.notice("LittyHelper channel=\(self.channel.rawValue, privacy: .public) service=\(self.channel.machServiceName, privacy: .public)")
        if let req = clientRequirement {
            logger.notice("LittyHelper XPC listening with code-signing requirement: \(req, privacy: .public)")
        } else {
            logger.warning("LittyHelper running without Team/Cert requirement (ad-hoc/unsigned dev build)")
        }
        listener.resume()
    }

    // MARK: - NSXPCListenerDelegate

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        if let requirement = clientRequirement {
            newConnection.setCodeSigningRequirement(requirement)
        }

        newConnection.exportedInterface = NSXPCInterface(with: LittyHelperProtocol.self)
        newConnection.exportedObject = self
        newConnection.invalidationHandler = { [weak self] in
            self?.logger.debug("XPC client connection invalidated")
        }
        newConnection.resume()
        return true
    }

    // MARK: - LittyHelperProtocol

    func ping(reply: @escaping @Sendable (Bool, String) -> Void) {
        reply(true, "LittyHelper 0.1.0 ready")
    }

    func heartbeat(reply: @escaping @Sendable (Bool) -> Void) {
        watchdog.recordHeartbeat()
        reply(true)
    }

    func getHelperStatus(reply: @escaping @Sendable (Bool, Bool, Bool, Int, String) -> Void) {
        let s = watchdog.status()
        reply(s.0, s.1, s.2, s.3, s.4)
    }

    func setLidClosedAwake(
        _ enabled: Bool,
        durationSeconds: Int,
        batteryFloorPercent: Int,
        maxBatteryTempC: Double,
        maxSoCTempC: Double,
        reply: @escaping @Sendable (Bool, String) -> Void
    ) {
        let res = watchdog.setLidClosedAwake(
            enabled: enabled,
            durationSeconds: durationSeconds,
            batteryFloorPercent: batteryFloorPercent,
            maxBatteryTempC: maxBatteryTempC,
            maxSoCTempC: maxSoCTempC
        )
        reply(res.ok, res.message)
    }

    func setFanManual(
        fanIndex: Int,
        targetRPM: Double,
        reply: @escaping @Sendable (Bool, String) -> Void
    ) {
        let res = watchdog.setFanManual(fanIndex: fanIndex, targetRPM: targetRPM)
        reply(res.ok, res.message)
    }

    func restoreAutoFans(reply: @escaping @Sendable (Bool, String) -> Void) {
        let res = watchdog.restoreAutoFans()
        reply(res.ok, res.message)
    }

    func setBatteryChargeLimit(
        _ enabled: Bool,
        limitPercent: Int,
        hysteresisPercent: Int,
        syncMagSafeLED: Bool,
        reply: @escaping @Sendable (Bool, String) -> Void
    ) {
        let res = watchdog.setBatteryChargeLimit(
            enabled: enabled,
            limitPercent: limitPercent,
            hysteresisPercent: hysteresisPercent,
            syncMagSafeLED: syncMagSafeLED
        )
        reply(res.ok, res.message)
    }

    func revertAllOverrides(reply: @escaping @Sendable (Bool) -> Void) {
        watchdog.revertAllOverrides()
        reply(true)
    }

    // MARK: - Dynamic Code-Signing Requirement Derivation

    /// Derives both the build channel (Prod vs Dev) and strict client code-signing requirement
    /// directly from LittyHelper's own signed binary so zero Team IDs are hardcoded and Dev/Prod never cross-talk.
    private static func inspectSelfCodeSigning() -> (channel: LittyChannel, clientRequirement: String?) {
        var selfCode: SecCode?
        guard SecCodeCopySelf(SecCSFlags(), &selfCode) == errSecSuccess, let code = selfCode else {
            return (.prod, nil)
        }

        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, SecCSFlags(), &staticCode) == errSecSuccess,
              let sCode = staticCode
        else {
            return (.prod, nil)
        }

        var infoCF: CFDictionary?
        let status = SecCodeCopySigningInformation(
            sCode,
            SecCSFlags(rawValue: kSecCSSigningInformation),
            &infoCF
        )
        guard status == errSecSuccess, let info = infoCF as? [String: Any] else {
            return (.prod, nil)
        }

        let selfID = info[kSecCodeInfoIdentifier as String] as? String
        let channel = LittyChannel.from(identifier: selfID)
        let appIDs = "(identifier \"\(channel.appBundleIdentifier)\" or identifier \"\(channel.cliBundleIdentifier)\")"

        // Case 1: Official Apple Developer ID / Development certificate -> pin to Team ID + Apple anchor.
        if let teamID = info[kSecCodeInfoTeamIdentifier as String] as? String, !teamID.isEmpty {
            return (channel, "\(appIDs) and anchor apple generic and certificate leaf[subject.OU] = \"\(teamID)\"")
        }

        // Case 2: Local self-signed Keychain Code Signing certificate -> pin to leaf subject CN.
        if let certs = info[kSecCodeInfoCertificates as String] as? [SecCertificate],
           let leaf = certs.first
        {
            var cnRef: CFString?
            if SecCertificateCopyCommonName(leaf, &cnRef) == errSecSuccess,
               let cn = cnRef as String?, !cn.isEmpty
            {
                let escaped = cn.replacingOccurrences(of: "\"", with: "\\\"")
                return (channel, "\(appIDs) and certificate leaf[subject.CN] = \"\(escaped)\"")
            }
        }

        return (channel, nil)
    }
}
