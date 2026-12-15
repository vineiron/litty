import Foundation

/// Non-negotiable hardware safety thresholds enforced by Litty & LittyHelper.
public struct SafetyLimits: Sendable, Equatable {
    public let fanThermalCutoffC: Double
    public let fanHeartbeatTimeoutSeconds: TimeInterval
    public let overrideHeartbeatTimeoutSeconds: TimeInterval
    public let clamshellBatteryFloorPercent: Int
    public let clamshellMaxBatteryTempC: Double
    public let clamshellMaxSoCTempC: Double

    public init(
        fanThermalCutoffC: Double = 95.0,
        fanHeartbeatTimeoutSeconds: TimeInterval = 10.0,
        overrideHeartbeatTimeoutSeconds: TimeInterval = 15.0,
        clamshellBatteryFloorPercent: Int = 20,
        clamshellMaxBatteryTempC: Double = 42.0,
        clamshellMaxSoCTempC: Double = 95.0
    ) {
        self.fanThermalCutoffC = fanThermalCutoffC
        self.fanHeartbeatTimeoutSeconds = fanHeartbeatTimeoutSeconds
        self.overrideHeartbeatTimeoutSeconds = overrideHeartbeatTimeoutSeconds
        self.clamshellBatteryFloorPercent = clamshellBatteryFloorPercent
        self.clamshellMaxBatteryTempC = clamshellMaxBatteryTempC
        self.clamshellMaxSoCTempC = clamshellMaxSoCTempC
    }

    public static let `default` = SafetyLimits()
}

public enum OverrideHeartbeatVerdict: Sendable, Equatable {
    case alive
    case revertAllOverrides(elapsedSeconds: TimeInterval)
}

public enum FanSafetyVerdict: Sendable, Equatable {
    case safe
    case forceRestoreAuto(reason: FanRevertReason)
}

public enum FanRevertReason: Sendable, Equatable {
    case thermalCeilingExceeded(tempC: Double, limitC: Double)
    case heartbeatExpired(elapsedSeconds: TimeInterval)
}

public enum ClamshellSafetyVerdict: Sendable, Equatable {
    case safe
    case disableKeepAwake(reason: ClamshellRevertReason)
}

public enum ClamshellRevertReason: Sendable, Equatable {
    case batteryBelowFloor(percent: Int, floorPercent: Int)
    case batteryOverheated(tempC: Double, limitC: Double)
    case socOverheated(tempC: Double, limitC: Double)
}

/// Pure, side-effect-free safety evaluation shared between LittyApp and LittyHelper.
public enum SafetyEvaluator {
    /// Universal fail-safe dead-man's switch: if Litty.app crashes or hangs while ANY hardware
    /// override (Fans, Battery Limit, or Lid-Closed Awake) is active, revert ALL overrides.
    public static func evaluateUniversalHeartbeat(
        secondsSinceLastHeartbeat: TimeInterval,
        limits: SafetyLimits = .default
    ) -> OverrideHeartbeatVerdict {
        if secondsSinceLastHeartbeat > limits.overrideHeartbeatTimeoutSeconds {
            return .revertAllOverrides(elapsedSeconds: secondsSinceLastHeartbeat)
        }
        return .alive
    }

    public static func evaluateFanOverride(
        socPeakC: Double?,
        secondsSinceLastHeartbeat: TimeInterval,
        limits: SafetyLimits = .default
    ) -> FanSafetyVerdict {
        if let socPeakC, socPeakC >= limits.fanThermalCutoffC {
            return .forceRestoreAuto(
                reason: .thermalCeilingExceeded(tempC: socPeakC, limitC: limits.fanThermalCutoffC)
            )
        }
        if secondsSinceLastHeartbeat > limits.fanHeartbeatTimeoutSeconds {
            return .forceRestoreAuto(
                reason: .heartbeatExpired(elapsedSeconds: secondsSinceLastHeartbeat)
            )
        }
        return .safe
    }

    public static func evaluateClamshellAwake(
        battery: BatterySnapshot?,
        socPeakC: Double?,
        limits: SafetyLimits = .default
    ) -> ClamshellSafetyVerdict {
        if let socPeakC, socPeakC >= limits.clamshellMaxSoCTempC {
            return .disableKeepAwake(
                reason: .socOverheated(tempC: socPeakC, limitC: limits.clamshellMaxSoCTempC)
            )
        }
        if let battery {
            if battery.temperatureC >= limits.clamshellMaxBatteryTempC {
                return .disableKeepAwake(
                    reason: .batteryOverheated(
                        tempC: battery.temperatureC,
                        limitC: limits.clamshellMaxBatteryTempC
                    )
                )
            }
            if !battery.isExternalConnected && battery.chargePercent <= limits.clamshellBatteryFloorPercent {
                return .disableKeepAwake(
                    reason: .batteryBelowFloor(
                        percent: battery.chargePercent,
                        floorPercent: limits.clamshellBatteryFloorPercent
                    )
                )
            }
        }
        return .safe
    }
}
