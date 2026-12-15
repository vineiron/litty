import Dispatch
import Foundation
import LittyCore
import OSLog

let logger = Logger(subsystem: "dev.litty.helper", category: "main")
let selfIdentity = HelperServer.inspectSelfCodeSigning()
logger.notice("LittyHelper daemon starting (uid=\(getuid()), channel=\(selfIdentity.channel.rawValue, privacy: .public))")

let smcController = SMCController()
let sleepController = SleepController(channel: selfIdentity.channel)
let watchdog = SafetyWatchdog(
    smcController: smcController,
    sleepController: sleepController,
    channel: selfIdentity.channel
)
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
