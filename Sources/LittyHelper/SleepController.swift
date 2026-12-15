import Foundation
import IOKit.pwr_mgt
import OSLog

/// Safe wrapper around Apple's official `/usr/bin/pmset -a disablesleep 1/0` + `IOPMAssertion`.
/// Hardcodes binary path and literal arguments — zero user strings ever enter `Process`.
final class SleepController {
    private let logger = Logger(subsystem: "dev.litty.helper", category: "sleep")
    private var idleAssertionID: IOPMAssertionID = 0
    private var hasAssertion: Bool = false

    private(set) var isSleepDisabled: Bool = false

    deinit {
        if isSleepDisabled || hasAssertion {
            _ = setSleepDisabled(false)
        }
    }

    @discardableResult
    func setSleepDisabled(_ disabled: Bool) -> (ok: Bool, message: String) {
        let argValue = disabled ? "1" : "0"
        let ok = runPmset(arguments: ["-a", "disablesleep", argValue])

        if disabled && ok {
            acquireIdleAssertionIfNeeded()
            isSleepDisabled = true
            logger.notice("Lid-Closed Keep-Awake enabled (pmset disablesleep 1)")
            return (true, "Lid-Closed Keep-Awake enabled")
        }

        if !disabled {
            releaseIdleAssertionIfNeeded()
            isSleepDisabled = false
            logger.notice("Lid-Closed Keep-Awake disabled (pmset disablesleep 0)")
            return (ok, ok ? "Normal sleep restored" : "Failed to reset pmset disablesleep")
        }

        return (false, "pmset disablesleep failed")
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
