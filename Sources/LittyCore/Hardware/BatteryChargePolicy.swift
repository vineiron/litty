import Foundation

/// Pure battery charge-limit sailing (hysteresis) policy shared by LittyApp and LittyHelper.
/// Avoids constant micro-cycling at the target cap (e.g., stop at 80%, resume at 75%).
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
        isCurrentlyInhibited: Bool
    ) -> BatteryChargeAction {
        guard isEnabled, limitPercent < 100 else {
            return isCurrentlyInhibited ? .allowCharging : .keepCurrent
        }

        if currentChargePercent >= limitPercent {
            return isCurrentlyInhibited ? .keepCurrent : .inhibitCharging
        }

        if currentChargePercent <= resumePercent {
            return isCurrentlyInhibited ? .allowCharging : .keepCurrent
        }

        // Inside sailing band (resumePercent < current < limitPercent): keep existing state.
        return .keepCurrent
    }

    /// Resolves the desired `ACLC` MagSafe LED mode when LED sync is enabled.
    public func desiredLEDMode(isChargingInhibited: Bool) -> MagSafeLEDMode? {
        guard syncMagSafeLED else { return nil }
        return isChargingInhibited ? .green : .systemAuto
    }
}
