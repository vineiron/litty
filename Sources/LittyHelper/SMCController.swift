import CLittyIOKit
import Foundation
import LittyCore
import OSLog

/// Root-privileged AppleSMC write driver for fans (`F*Md`/`F*Tg`) and battery (`CHTE` / `CH0B`+`CH0C` / `ACLC`).
/// Clamps all fan targets strictly to probed hardware bounds and preserves each fan's initial Auto mode byte.
final class SMCController {
    struct FanBounds {
        let index: Int
        let minRPM: Double
        let maxRPM: Double
        let targetType: FourCC
        let initialAutoModeByte: UInt8
    }

    private let logger = Logger(subsystem: "dev.litty.helper", category: "smc")
    private var smc = litty_smc_t(conn: 0, is_open: false)

    private(set) var fans: [FanBounds] = []
    private(set) var batteryBackend: BatterySMCBackend = .readOnlyNativeFallback
    private(set) var hasWritableACLC: Bool = false

    init() {
        guard litty_smc_open(&smc) == kIOReturnSuccess else {
            logger.error("Failed to open AppleSMC in LittyHelper")
            return
        }
        probeFans()
        probeBatteryBackend()
    }

    deinit {
        litty_smc_close(&smc)
    }

    // MARK: - Fan Control

    func setFanManual(fanIndex: Int, targetRPM: Double) -> (ok: Bool, message: String) {
        guard smc.is_open else { return (false, "AppleSMC unavailable") }
        guard let fan = fans.first(where: { $0.index == fanIndex }) else {
            return (false, "Fan \(fanIndex) not found on this Mac")
        }

        let clamped = min(max(targetRPM, fan.minRPM), fan.maxRPM)
        let manualModeByte: [UInt8] = [1]

        let modeResult = writeKey(.fanMode(index: fanIndex), bytes: manualModeByte)
        guard modeResult == kIOReturnSuccess else {
            return (false, "Failed to switch Fan \(fanIndex) to manual mode (kr=\(modeResult))")
        }

        let rpmBytes = encodeRPM(clamped, type: fan.targetType)
        let rpmResult = writeKey(.fanTarget(index: fanIndex), bytes: rpmBytes)
        guard rpmResult == kIOReturnSuccess else {
            _ = writeKey(.fanMode(index: fanIndex), bytes: [fan.initialAutoModeByte])
            return (false, "Failed to set Fan \(fanIndex) target RPM (kr=\(rpmResult))")
        }

        logger.info("Set Fan \(fanIndex) manual target to \(Int(clamped)) RPM")
        return (true, "Fan \(fanIndex + 1) set to \(Int(clamped)) RPM")
    }

    func restoreAutoFans() -> (ok: Bool, message: String) {
        guard smc.is_open else { return (false, "AppleSMC unavailable") }
        guard !fans.isEmpty else { return (true, "No physical fans") }

        var allOK = true
        for fan in fans {
            // Always write `0` first to hand control back to macOS `thermalmonitord` Auto PID!
            // (On Apple Silicon, `3` is firmware idle/0-RPM — writing `3` directly can leave fans parked at 0 RPM.)
            let kr = writeKey(.fanMode(index: fan.index), bytes: [0])
            if kr != kIOReturnSuccess {
                if fan.initialAutoModeByte != 0 {
                    let fallback = writeKey(.fanMode(index: fan.index), bytes: [fan.initialAutoModeByte])
                    if fallback != kIOReturnSuccess {
                        allOK = false
                        logger.error("Failed to restore Fan \(fan.index) Auto mode (kr=\(fallback))")
                    }
                } else {
                    allOK = false
                    logger.error("Failed to restore Fan \(fan.index) Auto mode (kr=\(kr))")
                }
            }
        }
        logger.notice("Restored all fans to macOS Auto control (ok=\(allOK))")
        return (allOK, allOK ? "Fans restored to Auto" : "Partial fan restore failure")
    }

    // MARK: - Battery Charge Limit

    func setChargingInhibited(_ inhibited: Bool) -> (ok: Bool, message: String) {
        guard smc.is_open else { return (false, "AppleSMC unavailable") }

        switch batteryBackend {
        case .chte:
            // CHTE (ui32 little-endian): 1 = inhibit charging, 0 = allow charging.
            let bytes: [UInt8] = inhibited ? [0x01, 0x00, 0x00, 0x00] : [0x00, 0x00, 0x00, 0x00]
            let kr = writeKey(.chte, bytes: bytes)
            if kr == kIOReturnSuccess {
                logger.info("CHTE charging inhibit = \(inhibited)")
                return (true, inhibited ? "Charging paused (CHTE)" : "Charging allowed (CHTE)")
            }
            return (false, "CHTE write failed (kr=\(String(format: "0x%08x", kr)))")

        case .ch0bCh0c:
            let val: [UInt8] = inhibited ? [0x02] : [0x00]
            let r1 = writeKey(.ch0b, bytes: val)
            let r2 = writeKey(.ch0c, bytes: val)
            if r1 == kIOReturnSuccess && r2 == kIOReturnSuccess {
                logger.info("CH0B/CH0C charging inhibit = \(inhibited)")
                return (true, inhibited ? "Charging paused (CH0B/CH0C)" : "Charging allowed (CH0B/CH0C)")
            }
            return (false, "CH0B/CH0C write failed")

        case .readOnlyNativeFallback:
            return (false, "Direct SMC battery writes are gated on this Mac/macOS — use native System Settings > Battery Charge Limit")
        }
    }

    func setMagSafeLED(_ mode: MagSafeLEDMode) {
        guard smc.is_open, hasWritableACLC else { return }
        _ = writeKey(.aclc, bytes: [mode.rawValue])
    }

    // MARK: - Probing & Encoding

    private func probeFans() {
        guard let countVal = readKey(.fanCount),
              let count = SMCCodec.decodeUInt8(countVal.bytes)
        else {
            return
        }

        let fanCount = min(Int(count), 4)
        for i in 0..<fanCount {
            let minVal = readKey(.fanMin(index: i))
            let maxVal = readKey(.fanMax(index: i))
            let targetVal = readKey(.fanTarget(index: i))
            let modeVal = readKey(.fanMode(index: i))

            let minRPM = minVal.flatMap { SMCCodec.decodeNumeric(type: $0.type, bytes: $0.bytes) } ?? 1200
            let maxRPM = maxVal.flatMap { SMCCodec.decodeNumeric(type: $0.type, bytes: $0.bytes) } ?? 5000
            let targetType = targetVal?.type ?? .typeFloat
            let rawMode = modeVal.flatMap { SMCCodec.decodeUInt8($0.bytes) } ?? 0
            // Never record manual mode (1) as the "auto" baseline.
            let safeAutoMode: UInt8 = (rawMode == 1) ? 0 : rawMode

            fans.append(
                FanBounds(
                    index: i,
                    minRPM: minRPM,
                    maxRPM: maxRPM,
                    targetType: targetType,
                    initialAutoModeByte: safeAutoMode
                )
            )
        }
        logger.info("Probed \(self.fans.count) physical fan(s)")
    }

    private func probeBatteryBackend() {
        let probe = SMCBatteryKeyProbe(
            hasWritableCHTE: isKeyWritable(.chte),
            hasWritableCH0B: isKeyWritable(.ch0b),
            hasWritableCH0C: isKeyWritable(.ch0c),
            hasWritableACLC: isKeyWritable(.aclc)
        )
        batteryBackend = probe.resolvedBackend
        hasWritableACLC = probe.hasWritableACLC
        logger.info("Detected battery SMC backend: \(self.batteryBackend.displayName, privacy: .public)")
    }

    private func readKey(_ key: FourCC) -> (type: FourCC, bytes: [UInt8])? {
        var val = litty_smc_val_t()
        guard litty_smc_read_key(&smc, key.rawValue, &val) == kIOReturnSuccess else {
            return nil
        }
        let count = min(Int(val.data_size), 32)
        let bytes = withUnsafeBytes(of: val.bytes) { Array($0.prefix(count)) }
        return (FourCC(rawValue: val.data_type), bytes)
    }

    private func isKeyWritable(_ key: FourCC) -> Bool {
        var info = litty_smc_key_info_t()
        guard litty_smc_get_key_info(&smc, key.rawValue, &info) == kIOReturnSuccess,
              info.smc_result == 0,
              info.data_size > 0
        else {
            return false
        }
        return SMCKeyAttributes(rawValue: info.data_attributes).contains(.writable)
    }

    private func writeKey(_ key: FourCC, bytes: [UInt8]) -> kern_return_t {
        bytes.withUnsafeBufferPointer { buf in
            guard let base = buf.baseAddress else { return kIOReturnBadArgument }
            return litty_smc_write_key(&smc, key.rawValue, base, UInt32(buf.count))
        }
    }

    private func encodeRPM(_ rpm: Double, type: FourCC) -> [UInt8] {
        switch type {
        case .typeFPE2:
            let scaled = UInt16(min(max(rpm * 4.0, 0), Double(UInt16.max)).rounded())
            return [UInt8((scaled >> 8) & 0xFF), UInt8(scaled & 0xFF)]
        default:
            var f = Float(rpm)
            return withUnsafeBytes(of: &f) { Array($0) }
        }
    }
}
