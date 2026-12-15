import Foundation

public enum LittyXPCConstants {
    public static let machServiceName = "dev.litty.helper"
    public static let daemonPlistName = "dev.litty.helper.plist"
    public static let appBundleIdentifier = "dev.litty.app"
    public static let cliBundleIdentifier = "dev.litty.cli"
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
