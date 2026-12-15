import Dispatch
import Foundation
import OSLog

let logger = Logger(subsystem: "dev.litty.helper", category: "main")
logger.notice("LittyHelper daemon starting (uid=\(getuid()))")

let smcController = SMCController()
let sleepController = SleepController()
let watchdog = SafetyWatchdog(smcController: smcController, sleepController: sleepController)
watchdog.sanitizeStaleStateOnLaunch()

// Guarantee clean hardware revert on SIGTERM / SIGINT (system shutdown, daemon disable, or restart).
signal(SIGTERM, SIG_IGN)
signal(SIGINT, SIG_IGN)

let signalQueue = DispatchQueue(label: "dev.litty.helper.signals")
let termSource = DispatchSource.makeSignalSource(signal: SIGTERM, queue: signalQueue)
let intSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: signalQueue)

let handleExit: () -> Void = {
    logger.notice("LittyHelper received termination signal — reverting all overrides")
    watchdog.revertAllOverrides()
    exit(0)
}
termSource.setEventHandler(handler: handleExit)
intSource.setEventHandler(handler: handleExit)
termSource.resume()
intSource.resume()

let server = HelperServer(watchdog: watchdog)
server.start()

dispatchMain()
