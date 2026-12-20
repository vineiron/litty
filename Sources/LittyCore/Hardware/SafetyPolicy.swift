import Foundation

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
    case revertThermalAndClamshellOverrides(elapsedSeconds: TimeInterval)
    case revertAllOverrides(elapsedSeconds: TimeInterval)
}

public enum FanSafetyVerdict: Sendable, Equatable {
    case safe
    case forceRestoreAuto(reason: FanRevertReason)
}

public enum FanRevertReason: Sendable, Equatable {
    case thermalCeilingExceeded(tempC: Double, limitC: Double)
    case heartbeatExpired(elapsedSeconds: TimeInterval)

    public var cutoffEventMessage: String {
        switch self {
        case let .thermalCeilingExceeded(tempC, _):
            "Manual Fans restored to Auto: SoC reached \(Int(tempC.rounded()))°C"
        case .heartbeatExpired:
            "Manual Fans restored to Auto: Litty became unresponsive"
        }
    }
}

public enum ClamshellSafetyVerdict: Sendable, Equatable {
    case safe
    case disableKeepAwake(reason: ClamshellRevertReason)
}

public enum ClamshellRevertReason: Sendable, Equatable {
    case batteryBelowFloor(percent: Int, floorPercent: Int)
    case batteryOverheated(tempC: Double, limitC: Double)
    case socOverheated(tempC: Double, limitC: Double)

    public var preflightMessage: String {
        switch self {
        case let .batteryBelowFloor(percent, floorPercent):
            "Blocked: battery is \(percent)% unplugged (≤\(floorPercent)% cutoff)"
        case let .batteryOverheated(tempC, limitC):
            "Blocked: battery is \(Int(tempC.rounded()))°C (≥\(Int(limitC.rounded()))°C cutoff)"
        case let .socOverheated(tempC, limitC):
            "Blocked: SoC is \(Int(tempC.rounded()))°C (≥\(Int(limitC.rounded()))°C cutoff)"
        }
    }

    public var cutoffEventMessage: String {
        switch self {
        case let .batteryBelowFloor(percent, _):
            "Lid-Closed Awake stopped: battery dropped to \(percent)% unplugged"
        case let .batteryOverheated(tempC, _):
            "Lid-Closed Awake stopped: battery reached \(Int(tempC.rounded()))°C"
        case let .socOverheated(tempC, _):
            "Lid-Closed Awake stopped: SoC reached \(Int(tempC.rounded()))°C"
        }
    }
}

public enum SafetyEvaluator {
    public static func evaluateUniversalHeartbeat(
        secondsSinceLastHeartbeat: TimeInterval,
        limits: SafetyLimits = .default,
        isSystemSleepingOrDarkWake: Bool = false,
        hasThermalOrClamshellOverride: Bool = true
    ) -> OverrideHeartbeatVerdict {
        if isSystemSleepingOrDarkWake && !hasThermalOrClamshellOverride {
            return .alive
        }
        if secondsSinceLastHeartbeat > limits.overrideHeartbeatTimeoutSeconds {
            return isSystemSleepingOrDarkWake
                ? .revertThermalAndClamshellOverrides(elapsedSeconds: secondsSinceLastHeartbeat)
                : .revertAllOverrides(elapsedSeconds: secondsSinceLastHeartbeat)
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
