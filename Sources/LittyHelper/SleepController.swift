import Foundation
import IOKit.pwr_mgt
import LittyCore
import OSLog

final class SleepController {
    private let logger = Logger(subsystem: "dev.litty.helper", category: "sleep")
    private let markerURL: URL
    private let batteryWakeEventID: String
    private var idleAssertionID: IOPMAssertionID = 0
    private var hasAssertion: Bool = false
    private var chargingIdleAssertionID: IOPMAssertionID = 0
    private var hasChargingIdleAssertion: Bool = false

    private(set) var isSleepDisabled: Bool = false
    private(set) var scheduledBatteryChargeWakeDate: Date?

    init(channel: LittyChannel = .prod) {
        let dir = URL(fileURLWithPath: "/Library/Application Support/Litty", isDirectory: true)
        self.markerURL = dir.appendingPathComponent("sleep_override.\(channel.rawValue).marker")
        self.batteryWakeEventID = "\(channel.machServiceName).battery-limit"
    }

    deinit {
        setPreventIdleSleepForCharging(false)
        purgeAllChannelBatteryChargeWakes()
        if isSleepDisabled || hasAssertion {
            _ = setSleepDisabled(false)
        }
    }

    var hasStaleOwnershipMarker: Bool {
        FileManager.default.fileExists(atPath: markerURL.path)
    }

    @discardableResult
    func setSleepDisabled(_ disabled: Bool) -> (ok: Bool, message: String) {
        let argValue = disabled ? "1" : "0"
        if disabled {
            writeOwnershipMarker()
        }

        let ok = runPmset(arguments: ["-a", "disablesleep", argValue])

        if disabled && ok {
            acquireIdleAssertionIfNeeded()
            isSleepDisabled = true
            logger.notice("Lid-Closed Keep-Awake enabled (pmset disablesleep 1)")
            return (true, "Lid-Closed Keep-Awake enabled")
        }

        if disabled && !ok {
            removeOwnershipMarker()
            return (false, "pmset disablesleep failed")
        }

        releaseIdleAssertionIfNeeded()
        isSleepDisabled = false
        if ok {
            removeOwnershipMarker()
        }
        logger.notice("Lid-Closed Keep-Awake disabled (pmset disablesleep 0, ok=\(ok))")
        return (ok, ok ? "Normal sleep restored" : "Failed to reset pmset disablesleep")
    }

    func setPreventIdleSleepForCharging(_ active: Bool) {
        if active {
            guard !hasChargingIdleAssertion else { return }
            var id: IOPMAssertionID = 0
            let kr = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Litty Battery Charge Limit active charging" as CFString,
                &id
            )
            if kr == kIOReturnSuccess {
                chargingIdleAssertionID = id
                hasChargingIdleAssertion = true
                logger.info("Acquired idle-sleep assertion while charging toward Battery Charge Limit")
            }
        } else {
            guard hasChargingIdleAssertion else { return }
            IOPMAssertionRelease(chargingIdleAssertionID)
            chargingIdleAssertionID = 0
            hasChargingIdleAssertion = false
            logger.info("Released Battery Charge Limit idle-sleep assertion")
        }
    }

    @discardableResult
    func scheduleBatteryChargeWake(afterSeconds: TimeInterval, now: Date = Date()) -> Bool {
        let clampedDelay = max(60.0, afterSeconds)
        let targetDate = Date(timeIntervalSince1970: floor(now.timeIntervalSince1970 + clampedDelay))

        guard BatteryLimitPolicy.shouldRescheduleSleepWake(
            existingWakeDate: scheduledBatteryChargeWakeDate,
            desiredWakeDate: targetDate,
            now: now
        ) else {
            return true
        }

        purgeAllChannelBatteryChargeWakes()

        let kr = IOPMSchedulePowerEvent(
            targetDate as CFDate,
            batteryWakeEventID as CFString,
            kIOPMAutoWake as CFString
        )
        if kr == kIOReturnSuccess {
            scheduledBatteryChargeWakeDate = targetDate
            logger.notice("Scheduled Dark Wake for Battery Charge Limit in \(Int(clampedDelay))s")
            return true
        }

        logger.error("Failed to schedule Battery Charge Limit wake (kr=\(String(format: "0x%08x", kr), privacy: .public))")
        return false
    }

    func cancelScheduledBatteryChargeWakeIfActive() {
        guard scheduledBatteryChargeWakeDate != nil else { return }
        purgeAllChannelBatteryChargeWakes()
    }

    func purgeAllChannelBatteryChargeWakes() {
        var cancelledCount = 0

        if let existing = scheduledBatteryChargeWakeDate {
            let kr = IOPMCancelScheduledPowerEvent(
                existing as CFDate,
                batteryWakeEventID as CFString,
                kIOPMAutoWake as CFString
            )
            if kr == kIOReturnSuccess {
                cancelledCount += 1
            }
            scheduledBatteryChargeWakeDate = nil
        }

        if let events = IOPMCopyScheduledPowerEvents()?.takeRetainedValue() as? [[String: Any]] {
            for event in events {
                guard let appName = event[kIOPMPowerEventAppNameKey] as? String,
                      appName == batteryWakeEventID,
                      let eventDate = event[kIOPMPowerEventTimeKey] as? Date
                else {
                    continue
                }
                let eventType = (event[kIOPMPowerEventTypeKey] as? String) ?? kIOPMAutoWake
                let kr = IOPMCancelScheduledPowerEvent(
                    eventDate as CFDate,
                    batteryWakeEventID as CFString,
                    eventType as CFString
                )
                if kr == kIOReturnSuccess {
                    cancelledCount += 1
                }
            }
        }

        if cancelledCount > 0 {
            logger.info("Cancelled \(cancelledCount) scheduled Battery Charge Limit wake(s)")
        }
    }

    private func writeOwnershipMarker() {
        let dir = markerURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? Data("1".utf8).write(to: markerURL, options: .atomic)
    }

    private func removeOwnershipMarker() {
        try? FileManager.default.removeItem(at: markerURL)
    }

    private func runPmset(arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            logger.error("Failed to invoke /usr/bin/pmset: \(error.localizedDescription)")
            return false
        }
    }

    private func acquireIdleAssertionIfNeeded() {
        guard !hasAssertion else { return }
        var id: IOPMAssertionID = 0
        let kr = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Litty Lid-Closed Keep-Awake" as CFString,
            &id
        )
        if kr == kIOReturnSuccess {
            idleAssertionID = id
            hasAssertion = true
        }
    }

    private func releaseIdleAssertionIfNeeded() {
        guard hasAssertion else { return }
        IOPMAssertionRelease(idleAssertionID)
        idleAssertionID = 0
        hasAssertion = false
    }
}
