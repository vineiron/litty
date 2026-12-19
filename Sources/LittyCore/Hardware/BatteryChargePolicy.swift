import Foundation

public enum BatteryChargeAction: Sendable, Equatable {
    case inhibitCharging
    case allowCharging
    case keepCurrent
}

public enum MagSafeLEDMode: UInt8, Sendable, Equatable {
    case systemAuto = 0x00
    case off = 0x01
    case green = 0x03
    case amber = 0x04
}

public struct BatteryLimitPolicy: Sendable, Equatable {
    public let isEnabled: Bool
    public let limitPercent: Int
    public let hysteresisPercent: Int
    public let syncMagSafeLED: Bool

    public init(
        isEnabled: Bool = false,
        limitPercent: Int = 80,
        hysteresisPercent: Int = 5,
        syncMagSafeLED: Bool = true
    ) {
        self.isEnabled = isEnabled
        self.limitPercent = min(max(limitPercent, 50), 100)
        self.hysteresisPercent = min(max(hysteresisPercent, 1), 15)
        self.syncMagSafeLED = syncMagSafeLED
    }

    public var resumePercent: Int {
        max(45, limitPercent - hysteresisPercent)
    }

    public func evaluate(
        currentChargePercent: Int,
        isCurrentlyInhibited: Bool,
        isHardwareCharging: Bool = false,
        didRaiseLimit: Bool = false
    ) -> BatteryChargeAction {
        guard isEnabled, limitPercent < 100 else {
            return isCurrentlyInhibited ? .allowCharging : .keepCurrent
        }

        if currentChargePercent >= limitPercent {
            return (isCurrentlyInhibited && !isHardwareCharging) ? .keepCurrent : .inhibitCharging
        }

        if didRaiseLimit || currentChargePercent <= resumePercent {
            return isCurrentlyInhibited ? .allowCharging : .keepCurrent
        }

        return .keepCurrent
    }

    public func shouldPreventIdleSleep(
        battery: BatterySnapshot?,
        clamshell: ClamshellSnapshot?,
        socPeakC: Double?,
        isChargingInhibited: Bool,
        isSystemSleepingOrDarkWake: Bool = false,
        limits: SafetyLimits = .default
    ) -> Bool {
        guard isEnabled, limitPercent < 100 else { return false }
        guard !isChargingInhibited, !isSystemSleepingOrDarkWake else { return false }
        guard let battery, battery.isExternalConnected else { return false }
        guard battery.chargePercent < limitPercent else { return false }
        if clamshell?.isLidClosed == true { return false }
        if battery.temperatureC >= limits.clamshellMaxBatteryTempC { return false }
        if let socPeakC, socPeakC >= limits.clamshellMaxSoCTempC { return false }
        return true
    }

    public func desiredLEDMode(isChargingInhibited: Bool) -> MagSafeLEDMode? {
        guard syncMagSafeLED else { return nil }
        return isChargingInhibited ? .green : .systemAuto
    }
}
