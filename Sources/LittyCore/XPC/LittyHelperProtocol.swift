import Foundation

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

@objc(LittyHelperProtocol)
public protocol LittyHelperProtocol {
    func ping(reply: @escaping @Sendable (Bool, String) -> Void)

    func heartbeat(reply: @escaping @Sendable (Bool) -> Void)

    func getHelperStatus(reply: @escaping @Sendable (Bool, Bool, Bool, Int, String) -> Void)

    func getLidAwakeRemainingSeconds(reply: @escaping @Sendable (Int) -> Void)

    func getLastSafetyEvent(reply: @escaping @Sendable (String, Double) -> Void)

    func clearLastSafetyEvent(reply: @escaping @Sendable (Bool) -> Void)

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
