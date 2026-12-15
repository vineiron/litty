import CLittyIOKit
import Foundation

/// Unprivileged hardware telemetry reader using 100% public IOKit APIs.
/// Caches discovered SMC thermal sensor keys once on initialization so polling stays < 1 ms.
public final class HardwareTelemetryReader {
    private var smc = litty_smc_t(conn: 0, is_open: false)
    private var discoveredCPUKeys: [FourCC] = []
    private var discoveredGPUKeys: [FourCC] = []
    private var cachedBatteryProbe = SMCBatteryKeyProbe(
        hasWritableCHTE: false,
        hasWritableCH0B: false,
        hasWritableCH0C: false,
        hasWritableACLC: false
    )

    public init() {
        if litty_smc_open(&smc) == kIOReturnSuccess {
            cachedBatteryProbe = probeBatteryKeys()
            discoverThermalKeys()
        }
    }

    deinit {
        litty_smc_close(&smc)
    }

    public func readSnapshot() -> HardwareTelemetry {
        let battery = readBattery()
        let clamshell = readClamshell()
        let fans = smc.is_open ? readFans() : []
        let thermals = readThermals(batteryTempC: battery?.temperatureC)

        return HardwareTelemetry(
            timestamp: Date(),
            battery: battery,
            fans: fans,
            thermals: thermals,
            clamshell: clamshell,
            batteryBackend: cachedBatteryProbe.resolvedBackend,
            hasMagSafeLED: cachedBatteryProbe.hasWritableACLC,
            smcAvailable: smc.is_open
        )
    }

    // MARK: - Unprivileged IORegistry Readers

    private func readBattery() -> BatterySnapshot? {
        var raw = litty_battery_raw_t()
        guard litty_read_smart_battery(&raw), raw.valid else {
            return nil
        }

        let voltageV = Double(raw.voltage_mv) / 1000.0
        let currentA = Double(raw.amperage_ma) / 1000.0
        let tempC = Double(raw.temperature_centi_c) / 100.0
        let loadW = Double(raw.system_load_mw) / 1000.0

        return BatterySnapshot(
            isInstalled: raw.battery_installed,
            isExternalConnected: raw.external_connected,
            isCharging: raw.is_charging,
            chargePercent: Int(raw.current_capacity_pct),
            rawMaxCapacitymAh: Int(raw.raw_max_capacity_mah),
            designCapacitymAh: Int(raw.design_capacity_mah),
            cycleCount: Int(raw.cycle_count),
            designCycleCount: Int(raw.design_cycle_count),
            voltageVolts: voltageV,
            currentAmps: currentA,
            temperatureC: tempC,
            systemLoadWatts: loadW
        )
    }

    private func readClamshell() -> ClamshellSnapshot? {
        var raw = litty_power_domain_raw_t()
        guard litty_read_power_domain(&raw), raw.valid else {
            return nil
        }
        return ClamshellSnapshot(
            isLidClosed: raw.clamshell_closed,
            isSleepDisabled: raw.sleep_disabled
        )
    }

    // MARK: - AppleSMC Read-Only Probes

    private func readSMCValue(_ key: FourCC) -> (type: FourCC, bytes: [UInt8])? {
        guard smc.is_open else { return nil }
        var val = litty_smc_val_t()
        guard litty_smc_read_key(&smc, key.rawValue, &val) == kIOReturnSuccess else {
            return nil
        }
        let count = min(Int(val.data_size), 32)
        let bytes = withUnsafeBytes(of: val.bytes) { rawBuf in
            Array(rawBuf.prefix(count))
        }
        return (FourCC(rawValue: val.data_type), bytes)
    }

    private func isKeyWritable(_ key: FourCC) -> Bool {
        guard smc.is_open else { return false }
        var info = litty_smc_key_info_t()
        guard litty_smc_get_key_info(&smc, key.rawValue, &info) == kIOReturnSuccess else {
            return false
        }
        guard info.smc_result == 0, info.data_size > 0 else {
            return false
        }
        let attrs = SMCKeyAttributes(rawValue: info.data_attributes)
        return attrs.contains(.writable)
    }

    private func probeBatteryKeys() -> SMCBatteryKeyProbe {
        SMCBatteryKeyProbe(
            hasWritableCHTE: isKeyWritable(.chte),
            hasWritableCH0B: isKeyWritable(.ch0b),
            hasWritableCH0C: isKeyWritable(.ch0c),
            hasWritableACLC: isKeyWritable(.aclc)
        )
    }

    private func readFans() -> [FanSnapshot] {
        guard let countVal = readSMCValue(.fanCount),
              let countByte = SMCCodec.decodeUInt8(countVal.bytes)
        else {
            return []
        }

        let fanCount = min(Int(countByte), 4)
        guard fanCount > 0 else { return [] }

        var result: [FanSnapshot] = []
        result.reserveCapacity(fanCount)

        for i in 0..<fanCount {
            let actual = readSMCValue(.fanActual(index: i))
                .flatMap { SMCCodec.decodeNumeric(type: $0.type, bytes: $0.bytes) } ?? 0
            let minRPM = readSMCValue(.fanMin(index: i))
                .flatMap { SMCCodec.decodeNumeric(type: $0.type, bytes: $0.bytes) } ?? 0
            let maxRPM = readSMCValue(.fanMax(index: i))
                .flatMap { SMCCodec.decodeNumeric(type: $0.type, bytes: $0.bytes) } ?? 0
            let targetRPM = readSMCValue(.fanTarget(index: i))
                .flatMap { SMCCodec.decodeNumeric(type: $0.type, bytes: $0.bytes) } ?? 0
            let modeByte = readSMCValue(.fanMode(index: i))
                .flatMap { SMCCodec.decodeUInt8($0.bytes) } ?? 0

            result.append(
                FanSnapshot(
                    index: i,
                    actualRPM: actual,
                    minRPM: minRPM,
                    maxRPM: maxRPM,
                    targetRPM: targetRPM,
                    modeByte: modeByte
                )
            )
        }
        return result
    }

    private func discoverThermalKeys() {
        guard smc.is_open,
              let countVal = readSMCValue(.keyCount),
              let totalKeys = SMCCodec.decodeUInt32BE(countVal.bytes)
        else {
            return
        }

        let limit = min(totalKeys, 2048)
        for index in 0..<limit {
            var rawKey: UInt32 = 0
            guard litty_smc_get_key_at_index(&smc, index, &rawKey) == kIOReturnSuccess else {
                continue
            }
            let key = FourCC(rawValue: rawKey)
            guard let category = SMCCodec.thermalCategory(for: key) else {
                continue
            }
            // Verify the key actually yields a sensible Celsius temperature (10°C..120°C).
            guard let reading = readSMCValue(key),
                  let tempC = SMCCodec.decodeNumeric(type: reading.type, bytes: reading.bytes),
                  tempC >= 10.0 && tempC <= 120.0
            else {
                continue
            }

            switch category {
            case .cpu: discoveredCPUKeys.append(key)
            case .gpu: discoveredGPUKeys.append(key)
            }
        }
    }

    private func readThermals(batteryTempC: Double?) -> ThermalSnapshot {
        var cpuMax: Double?
        var gpuMax: Double?
        var activeCount = 0

        if smc.is_open {
            for key in discoveredCPUKeys {
                if let val = readSMCValue(key),
                   let temp = SMCCodec.decodeNumeric(type: val.type, bytes: val.bytes),
                   temp >= 10.0 && temp <= 125.0
                {
                    activeCount += 1
                    cpuMax = max(cpuMax ?? temp, temp)
                }
            }
            for key in discoveredGPUKeys {
                if let val = readSMCValue(key),
                   let temp = SMCCodec.decodeNumeric(type: val.type, bytes: val.bytes),
                   temp >= 10.0 && temp <= 125.0
                {
                    activeCount += 1
                    gpuMax = max(gpuMax ?? temp, temp)
                }
            }
        }

        return ThermalSnapshot(
            cpuMaxC: cpuMax,
            gpuMaxC: gpuMax,
            batteryC: batteryTempC,
            activeSensorCount: activeCount
        )
    }
}
