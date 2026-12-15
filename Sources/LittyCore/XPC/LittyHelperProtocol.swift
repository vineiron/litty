import Foundation

/// Clean build-channel isolation so `Litty.app` (Prod) and `Litty Dev.app` (Dev)
/// can coexist side-by-side with completely separate TCC permissions, UserDefaults,
/// LaunchDaemon Mach services, and menu bar identities.
public enum LittyChannel: String, Sendable, Equatable {
    case prod
    case dev

    public static func from(identifier: String?) -> LittyChannel {
        guard let id = identifier else { return .prod }
        return id.hasSuffix(".dev") ? .dev : .prod
    }

    public static var currentMainBundle: LittyChannel {
        from(identifier: Bundle.main.bundleIdentifier)
    }

    public var isDev: Bool { self == .dev }

    public var displayName: String {
        self == .dev ? "Litty Dev" : "Litty"
    }

    public var appBundleIdentifier: String {
        self == .dev ? "dev.litty.app.dev" : "dev.litty.app"
    }

    public var cliBundleIdentifier: String {
        self == .dev ? "dev.litty.cli.dev" : "dev.litty.cli"
    }

    public var machServiceName: String {
        self == .dev ? "dev.litty.helper.dev" : "dev.litty.helper"
    }

    public var daemonPlistName: String {
        "\(machServiceName).plist"
    }

    public var configPrefix: String {
        self == .dev ? "dev.litty.dev.config." : "dev.litty.config."
    }
}

/// Strictly typed, least-privilege Mach XPC contract between `Litty.app` (and future `litty` CLI)
/// and the opt-in privileged `LittyHelper` daemon (`SMAppService.daemon`).
///
/// Zero arbitrary shell commands or raw SMC key writes are ever exposed.
@objc(LittyHelperProtocol)
public protocol LittyHelperProtocol {
    func ping(reply: @escaping @Sendable (Bool, String) -> Void)

    func heartbeat(reply: @escaping @Sendable (Bool) -> Void)

    /// Returns `(lidAwakeActive, fanManualActive, batteryLimitEnabled, batteryLimitPercent, smcBackendName)`.
    func getHelperStatus(reply: @escaping @Sendable (Bool, Bool, Bool, Int, String) -> Void)

    func setLidClosedAwake(
        _ enabled: Bool,
        durationSeconds: Int,
        batteryFloorPercent: Int,
        maxBatteryTempC: Double,
        maxSoCTempC: Double,
        reply: @escaping @Sendable (Bool, String) -> Void
    )

    func setFanManual(
        fanIndex: Int,
        targetRPM: Double,
        reply: @escaping @Sendable (Bool, String) -> Void
    )

    func restoreAutoFans(reply: @escaping @Sendable (Bool, String) -> Void)

    func setBatteryChargeLimit(
        _ enabled: Bool,
        limitPercent: Int,
        hysteresisPercent: Int,
        syncMagSafeLED: Bool,
        reply: @escaping @Sendable (Bool, String) -> Void
    )

    func revertAllOverrides(reply: @escaping @Sendable (Bool) -> Void)
}
