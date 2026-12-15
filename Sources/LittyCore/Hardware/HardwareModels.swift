import Foundation

public struct BatterySnapshot: Sendable, Equatable {
    public let isInstalled: Bool
    public let isExternalConnected: Bool
    public let isCharging: Bool
    public let chargePercent: Int
    public let rawMaxCapacitymAh: Int
    public let designCapacitymAh: Int
    public let cycleCount: Int
    public let designCycleCount: Int
    public let voltageVolts: Double
    /// Signed current in Amps (negative = discharging, positive = charging).
    public let currentAmps: Double
    public let temperatureC: Double
    public let systemLoadWatts: Double

    public init(
        isInstalled: Bool,
        isExternalConnected: Bool,
        isCharging: Bool,
        chargePercent: Int,
        rawMaxCapacitymAh: Int,
        designCapacitymAh: Int,
        cycleCount: Int,
        designCycleCount: Int,
        voltageVolts: Double,
        currentAmps: Double,
        temperatureC: Double,
        systemLoadWatts: Double
    ) {
        self.isInstalled = isInstalled
        self.isExternalConnected = isExternalConnected
        self.isCharging = isCharging
        self.chargePercent = chargePercent
        self.rawMaxCapacitymAh = rawMaxCapacitymAh
        self.designCapacitymAh = designCapacitymAh
        self.cycleCount = cycleCount
        self.designCycleCount = designCycleCount
        self.voltageVolts = voltageVolts
        self.currentAmps = currentAmps
        self.temperatureC = temperatureC
        self.systemLoadWatts = systemLoadWatts
    }

    /// Real maximum capacity as a percentage of factory design capacity.
    public var healthPercent: Double? {
        guard designCapacitymAh > 0, rawMaxCapacitymAh > 0 else { return nil }
        return (Double(rawMaxCapacitymAh) / Double(designCapacitymAh)) * 100.0
    }

    /// Signed battery power flow in Watts (negative = discharging, positive = charging).
    public var batteryPowerWatts: Double {
        voltageVolts * currentAmps
    }

    public var statusText: String {
        if isCharging {
            return "Charging"
        } else if isExternalConnected {
            return "Plugged In (Not Charging)"
        } else {
            return "On Battery"
        }
    }
}

public struct FanSnapshot: Sendable, Equatable {
    public let index: Int
    public let actualRPM: Double
    public let minRPM: Double
    public let maxRPM: Double
    public let targetRPM: Double
    /// Raw hardware mode byte (`0` or `3` in Auto on Apple Silicon, `1` in Manual).
    public let modeByte: UInt8

    public init(
        index: Int,
        actualRPM: Double,
        minRPM: Double,
        maxRPM: Double,
        targetRPM: Double,
        modeByte: UInt8
    ) {
        self.index = index
        self.actualRPM = actualRPM
        self.minRPM = minRPM
        self.maxRPM = maxRPM
        self.targetRPM = targetRPM
        self.modeByte = modeByte
    }

    public var isManualMode: Bool {
        modeByte == 1
    }

    public var speedPercent: Double {
        guard maxRPM > 0 else { return 0 }
        return min(max(actualRPM / maxRPM, 0), 1) * 100.0
    }
}

public struct ThermalSnapshot: Sendable, Equatable {
    public let cpuMaxC: Double?
    public let gpuMaxC: Double?
    public let batteryC: Double?
    public let activeSensorCount: Int

    public init(
        cpuMaxC: Double?,
        gpuMaxC: Double?,
        batteryC: Double?,
        activeSensorCount: Int
    ) {
        self.cpuMaxC = cpuMaxC
        self.gpuMaxC = gpuMaxC
        self.batteryC = batteryC
        self.activeSensorCount = activeSensorCount
    }

    /// Highest SoC temperature (CPU or GPU) used by safety watchdogs.
    public var socPeakC: Double? {
        switch (cpuMaxC, gpuMaxC) {
        case let (cpu?, gpu?): max(cpu, gpu)
        case let (cpu?, nil): cpu
        case let (nil, gpu?): gpu
        case (nil, nil): nil
        }
    }
}

public struct ClamshellSnapshot: Sendable, Equatable {
    public let isLidClosed: Bool
    public let isSleepDisabled: Bool

    public init(isLidClosed: Bool, isSleepDisabled: Bool) {
        self.isLidClosed = isLidClosed
        self.isSleepDisabled = isSleepDisabled
    }
}

public struct HardwareTelemetry: Sendable, Equatable {
    public let timestamp: Date
    public let battery: BatterySnapshot?
    public let fans: [FanSnapshot]
    public let thermals: ThermalSnapshot
    public let clamshell: ClamshellSnapshot?
    public let batteryBackend: BatterySMCBackend
    public let hasMagSafeLED: Bool
    public let smcAvailable: Bool

    public init(
        timestamp: Date = Date(),
        battery: BatterySnapshot?,
        fans: [FanSnapshot],
        thermals: ThermalSnapshot,
        clamshell: ClamshellSnapshot?,
        batteryBackend: BatterySMCBackend,
        hasMagSafeLED: Bool,
        smcAvailable: Bool
    ) {
        self.timestamp = timestamp
        self.battery = battery
        self.fans = fans
        self.thermals = thermals
        self.clamshell = clamshell
        self.batteryBackend = batteryBackend
        self.hasMagSafeLED = hasMagSafeLED
        self.smcAvailable = smcAvailable
    }

    public var isFanless: Bool {
        smcAvailable && fans.isEmpty
    }
}
