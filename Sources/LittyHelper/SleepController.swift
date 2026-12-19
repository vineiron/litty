import Foundation
import IOKit.pwr_mgt
import LittyCore
import OSLog

final class SleepController {
    private let logger = Logger(subsystem: "dev.litty.helper", category: "sleep")
    private let markerURL: URL
    private var idleAssertionID: IOPMAssertionID = 0
    private var hasAssertion: Bool = false
    private var chargingIdleAssertionID: IOPMAssertionID = 0
    private var hasChargingIdleAssertion: Bool = false

    private(set) var isSleepDisabled: Bool = false

    init(channel: LittyChannel = .prod) {
        let dir = URL(fileURLWithPath: "/Library/Application Support/Litty", isDirectory: true)
        self.markerURL = dir.appendingPathComponent("sleep_override.\(channel.rawValue).marker")
    }

    deinit {
        setPreventIdleSleepForCharging(false)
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
