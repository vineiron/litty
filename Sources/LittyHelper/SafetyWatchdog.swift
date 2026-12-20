import CLittyIOKit
import Foundation
import LittyCore
import OSLog

private func safetyWatchdogPowerCallback(
    event: litty_power_event_t,
    context: UnsafeMutableRawPointer?
) {
    guard let context else { return }
    let watchdog = Unmanaged<SafetyWatchdog>.fromOpaque(context).takeUnretainedValue()
    watchdog.handlePowerEventOnQueue(event)
}

final class SafetyWatchdog: @unchecked Sendable {
    private let logger = Logger(subsystem: "dev.litty.helper", category: "watchdog")
    private let queue = DispatchQueue(label: "dev.litty.helper.watchdog", qos: .utility)

    private let telemetryReader = HardwareTelemetryReader()
    private let smcController: SMCController
    private let sleepController: SleepController
    private let batteryMarkerURL: URL
    private let powerMonitorStorage: UnsafeMutablePointer<litty_power_monitor_t>

    private var timer: DispatchSourceTimer?

    private var lidAwakeActive: Bool = false
    private var lidAwakeDeadlineUptime: TimeInterval?
    private var lidSafetyLimits: SafetyLimits = .default

    private var fanManualActive: Bool = false
    private var lastHeartbeatUptime: TimeInterval = ProcessInfo.processInfo.systemUptime
    private var isSystemSleepingOrDarkWake: Bool = false

    private var batteryPolicy = BatteryLimitPolicy(isEnabled: false)
    private var isChargingInhibited: Bool = false
    private var lastSafetyEventMessage: String = ""
    private var lastSafetyEventTimestamp: Double = 0

    init(
        smcController: SMCController,
        sleepController: SleepController,
        channel: LittyChannel = .prod
    ) {
        self.smcController = smcController
        self.sleepController = sleepController
        let dir = URL(fileURLWithPath: "/Library/Application Support/Litty", isDirectory: true)
        self.batteryMarkerURL = dir.appendingPathComponent("battery_override.\(channel.rawValue).marker")
        self.powerMonitorStorage = UnsafeMutablePointer<litty_power_monitor_t>.allocate(capacity: 1)
        self.powerMonitorStorage.initialize(to: litty_power_monitor_t())

        let started = litty_power_monitor_start(
            powerMonitorStorage,
            queue,
            safetyWatchdogPowerCallback,
            Unmanaged.passUnretained(self).toOpaque()
        )
        if !started {
            logger.warning("Failed to start IOKit system sleep/wake monitor")
        }
    }

    deinit {
        litty_power_monitor_stop(powerMonitorStorage)
        powerMonitorStorage.deinitialize(count: 1)
        powerMonitorStorage.deallocate()
    }

    fileprivate func handlePowerEventOnQueue(_ event: litty_power_event_t) {
        switch event {
        case LITTY_POWER_EVENT_WILL_SLEEP:
            isSystemSleepingOrDarkWake = true
            sleepController.setPreventIdleSleepForCharging(false)
            logger.notice("System entering sleep; pausing battery-only heartbeat timeout and syncing charge-cap wake")
            if batteryPolicy.isEnabled {
                let snap = telemetryReader.readSnapshot()
                _ = applyBatteryPolicy(snapshot: snap)
            } else {
                sleepController.purgeAllChannelBatteryChargeWakes()
            }
        case LITTY_POWER_EVENT_HAS_POWERED_ON:
            isSystemSleepingOrDarkWake = false
            sleepController.purgeAllChannelBatteryChargeWakes()
            lastHeartbeatUptime = ProcessInfo.processInfo.systemUptime
            logger.notice("System completed full wake; resuming heartbeat supervision")
            if batteryPolicy.isEnabled {
                let snap = telemetryReader.readSnapshot()
                _ = applyBatteryPolicy(snapshot: snap)
            }
        default:
            break
        }
    }

    func sanitizeStaleStateOnLaunch() {
        queue.sync {
            sleepController.purgeAllChannelBatteryChargeWakes()
            let snap = telemetryReader.readSnapshot()

            if sleepController.hasStaleOwnershipMarker {
                logger.warning("Detected stale Litty sleep override marker on launch — restoring normal sleep")
                _ = sleepController.setSleepDisabled(false)
            } else if snap.clamshell?.isSleepDisabled == true {
                logger.info("SleepDisabled=1 present without Litty ownership marker; leaving untouched")
            }

            if snap.fans.contains(where: { $0.isManualMode }) {
                logger.warning("Detected manual fan mode on cold daemon launch — restoring macOS Auto fans")
                _ = smcController.restoreAutoFans()
            }

            if FileManager.default.fileExists(atPath: batteryMarkerURL.path) {
                logger.warning("Detected stale Litty battery override marker on launch — restoring normal charging")
                _ = smcController.setChargingInhibited(false)
                smcController.setMagSafeLED(.systemAuto)
                try? FileManager.default.removeItem(at: batteryMarkerURL)
            }
        }
    }

    func recordHeartbeat() {
        queue.async {
            self.lastHeartbeatUptime = ProcessInfo.processInfo.systemUptime
        }
    }

    func status() -> (Bool, Bool, Bool, Int, String) {
        queue.sync {
            (
                lidAwakeActive,
                fanManualActive,
                batteryPolicy.isEnabled,
                batteryPolicy.limitPercent,
                smcController.batteryBackend.displayName
            )
        }
    }

    func lidAwakeRemainingSeconds() -> Int {
        queue.sync {
            guard lidAwakeActive else { return 0 }
            guard let deadline = lidAwakeDeadlineUptime else { return -1 }
            return max(1, Int(ceil(deadline - ProcessInfo.processInfo.systemUptime)))
        }
    }

    func lastSafetyEvent() -> (message: String, timestamp: Double) {
        queue.sync {
            (lastSafetyEventMessage, lastSafetyEventTimestamp)
        }
    }

    func clearLastSafetyEvent() {
        queue.sync {
            lastSafetyEventMessage = ""
            lastSafetyEventTimestamp = 0
        }
    }

    private func recordSafetyEventLocked(_ message: String) {
        lastSafetyEventMessage = message
        lastSafetyEventTimestamp = Date().timeIntervalSince1970
    }

    func setLidClosedAwake(
        enabled: Bool,
        durationSeconds: Int,
        batteryFloorPercent: Int,
        maxBatteryTempC: Double,
        maxSoCTempC: Double
    ) -> (ok: Bool, message: String) {
        queue.sync {
            guard enabled else {
                lidAwakeActive = false
                lidAwakeDeadlineUptime = nil
                let res = sleepController.setSleepDisabled(false)
                updateTimerState()
                return res
            }

            let limits = SafetyLimits(
                fanThermalCutoffC: 95.0,
                fanHeartbeatTimeoutSeconds: 10.0,
                overrideHeartbeatTimeoutSeconds: 15.0,
                clamshellBatteryFloorPercent: min(max(batteryFloorPercent, 10), 80),
                clamshellMaxBatteryTempC: min(max(maxBatteryTempC, 35.0), 45.0),
                clamshellMaxSoCTempC: min(max(maxSoCTempC, 80.0), 100.0)
            )

            let snap = telemetryReader.readSnapshot()
            let preflight = SafetyEvaluator.evaluateClamshellAwake(
                battery: snap.battery,
                socPeakC: snap.thermals.socPeakC,
                limits: limits
            )
            if case let .disableKeepAwake(reason) = preflight {
                return (false, reason.preflightMessage)
            }

            let res = sleepController.setSleepDisabled(true)
            if res.ok {
                lidAwakeActive = true
                lidSafetyLimits = limits
                lastHeartbeatUptime = ProcessInfo.processInfo.systemUptime
                lidAwakeDeadlineUptime = durationSeconds > 0
                    ? ProcessInfo.processInfo.systemUptime + TimeInterval(durationSeconds)
                    : nil
                updateTimerState()
            }
            return res
        }
    }

    func setFanManual(fanIndex: Int, targetRPM: Double) -> (ok: Bool, message: String) {
        queue.sync {
            let snap = telemetryReader.readSnapshot()
            if let peak = snap.thermals.socPeakC, peak >= SafetyLimits.default.fanThermalCutoffC {
                _ = smcController.restoreAutoFans()
                fanManualActive = false
                updateTimerState()
                return (false, "SoC temperature (\(Int(peak))°C) exceeds 95°C safety ceiling; keeping Auto")
            }

            let res = smcController.setFanManual(fanIndex: fanIndex, targetRPM: targetRPM)
            if res.ok {
                fanManualActive = true
                lastHeartbeatUptime = ProcessInfo.processInfo.systemUptime
                updateTimerState()
            }
            return res
        }
    }

    func restoreAutoFans() -> (ok: Bool, message: String) {
        queue.sync {
            fanManualActive = false
            let res = smcController.restoreAutoFans()
            updateTimerState()
            return res
        }
    }

    func setBatteryChargeLimit(
        enabled: Bool,
        limitPercent: Int,
        hysteresisPercent: Int,
        syncMagSafeLED: Bool
    ) -> (ok: Bool, message: String) {
        queue.sync {
            if enabled && smcController.batteryBackend == .readOnlyNativeFallback {
                batteryPolicy = BatteryLimitPolicy(isEnabled: false)
                sleepController.setPreventIdleSleepForCharging(false)
                sleepController.purgeAllChannelBatteryChargeWakes()
                removeBatteryMarker()
                updateTimerState()
                return (
                    false,
                    "Direct SMC battery control is gated on this Mac/macOS; use native System Settings > Battery Charge Limit"
                )
            }

            let previousPolicy = batteryPolicy
            batteryPolicy = BatteryLimitPolicy(
                isEnabled: enabled,
                limitPercent: limitPercent,
                hysteresisPercent: hysteresisPercent,
                syncMagSafeLED: syncMagSafeLED
            )
            let didRaiseLimit = previousPolicy.isEnabled
                && enabled
                && batteryPolicy.limitPercent > previousPolicy.limitPercent

            if enabled {
                lastHeartbeatUptime = ProcessInfo.processInfo.systemUptime
                writeBatteryMarker()
            } else {
                sleepController.purgeAllChannelBatteryChargeWakes()
                removeBatteryMarker()
            }

            let snap = telemetryReader.readSnapshot()
            let applyRes = applyBatteryPolicy(
                snapshot: snap,
                forceApply: enabled,
                didRaiseLimit: didRaiseLimit
            )
            if enabled && !applyRes.ok {
                batteryPolicy = BatteryLimitPolicy(isEnabled: false)
                sleepController.setPreventIdleSleepForCharging(false)
                sleepController.purgeAllChannelBatteryChargeWakes()
                removeBatteryMarker()
                updateTimerState()
                return (false, applyRes.message)
            }
            updateTimerState()
            return (true, applyRes.message)
        }
    }

    func revertAllOverrides() {
        queue.sync {
            revertAllOverridesLocked(reason: "explicit revert")
        }
    }

    private func revertAllOverridesLocked(reason: String) {
        logger.notice("Reverting ALL privileged hardware overrides (\(reason, privacy: .public))")
        sleepController.setPreventIdleSleepForCharging(false)
        sleepController.purgeAllChannelBatteryChargeWakes()
        if lidAwakeActive || sleepController.hasStaleOwnershipMarker {
            lidAwakeActive = false
            lidAwakeDeadlineUptime = nil
            _ = sleepController.setSleepDisabled(false)
        }
        if fanManualActive {
            fanManualActive = false
            _ = smcController.restoreAutoFans()
        }
        if batteryPolicy.isEnabled || isChargingInhibited {
            batteryPolicy = BatteryLimitPolicy(isEnabled: false)
            _ = smcController.setChargingInhibited(false)
            smcController.setMagSafeLED(.systemAuto)
            isChargingInhibited = false
            removeBatteryMarker()
        }
        stopTimer()
    }

    private func updateTimerState() {
        let needsWatchdog = lidAwakeActive || fanManualActive || batteryPolicy.isEnabled
        if needsWatchdog {
            startTimerIfNeeded()
        } else {
            stopTimer()
        }
    }

    private func startTimerIfNeeded() {
        guard timer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 3.0, repeating: 3.0, leeway: .milliseconds(300))
        t.setEventHandler { [weak self] in
            self?.tick()
        }
        t.resume()
        timer = t
        logger.info("SafetyWatchdog timer started (3s cadence)")
    }

    private func stopTimer() {
        timer?.cancel()
        timer = nil
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = max(0, now - lastHeartbeatUptime)

        if lidAwakeActive || fanManualActive || batteryPolicy.isEnabled {
            let hbVerdict = SafetyEvaluator.evaluateUniversalHeartbeat(
                secondsSinceLastHeartbeat: elapsed,
                limits: lidSafetyLimits,
                isSystemSleepingOrDarkWake: isSystemSleepingOrDarkWake,
                hasThermalOrClamshellOverride: fanManualActive || lidAwakeActive
            )
            switch hbVerdict {
            case .alive:
                break
            case let .revertThermalAndClamshellOverrides(expiredSeconds):
                logger.warning("SafetyWatchdog Dark Wake heartbeat timeout (\(Int(expiredSeconds))s) — reverting thermal/clamshell overrides while preserving Battery Charge Limit")
                if fanManualActive {
                    fanManualActive = false
                    _ = smcController.restoreAutoFans()
                    recordSafetyEventLocked(FanRevertReason.heartbeatExpired(elapsedSeconds: expiredSeconds).cutoffEventMessage)
                }
                if lidAwakeActive {
                    lidAwakeActive = false
                    lidAwakeDeadlineUptime = nil
                    _ = sleepController.setSleepDisabled(false)
                    recordSafetyEventLocked("Lid-Closed Awake stopped: Litty became unresponsive during sleep")
                }
            case .revertAllOverrides:
                logger.warning("SafetyWatchdog universal heartbeat timeout (\(Int(elapsed))s) — reverting ALL overrides")
                revertAllOverridesLocked(reason: "client heartbeat timeout")
                return
            }
        }

        let snap = telemetryReader.readSnapshot()

        if fanManualActive {
            let verdict = SafetyEvaluator.evaluateFanOverride(
                socPeakC: snap.thermals.socPeakC,
                secondsSinceLastHeartbeat: elapsed
            )
            if case let .forceRestoreAuto(reason) = verdict {
                logger.warning("SafetyWatchdog restoring Auto fans: \(String(describing: reason), privacy: .public)")
                fanManualActive = false
                _ = smcController.restoreAutoFans()
                recordSafetyEventLocked(reason.cutoffEventMessage)
            }
        }

        if lidAwakeActive {
            if let deadline = lidAwakeDeadlineUptime, now >= deadline {
                logger.notice("Lid-Closed Keep-Awake session timer finished — restoring normal sleep")
                lidAwakeActive = false
                lidAwakeDeadlineUptime = nil
                _ = sleepController.setSleepDisabled(false)
                recordSafetyEventLocked("Lid-Closed Awake timer finished; normal sleep restored")
            } else {
                let verdict = SafetyEvaluator.evaluateClamshellAwake(
                    battery: snap.battery,
                    socPeakC: snap.thermals.socPeakC,
                    limits: lidSafetyLimits
                )
                if case let .disableKeepAwake(reason) = verdict {
                    logger.warning("SafetyWatchdog disabling Lid-Closed Awake: \(String(describing: reason), privacy: .public)")
                    lidAwakeActive = false
                    lidAwakeDeadlineUptime = nil
                    _ = sleepController.setSleepDisabled(false)
                    recordSafetyEventLocked(reason.cutoffEventMessage)
                }
            }
        }

        if batteryPolicy.isEnabled {
            _ = applyBatteryPolicy(snapshot: snap)
        } else {
            sleepController.setPreventIdleSleepForCharging(false)
            sleepController.cancelScheduledBatteryChargeWakeIfActive()
        }

        updateTimerState()
    }

    private func applyBatteryPolicy(
        snapshot: HardwareTelemetry,
        forceApply: Bool = false,
        didRaiseLimit: Bool = false
    ) -> (ok: Bool, message: String) {
        guard let battery = snapshot.battery else {
            sleepController.setPreventIdleSleepForCharging(false)
            sleepController.cancelScheduledBatteryChargeWakeIfActive()
            return (false, "Battery telemetry unavailable")
        }

        let action = batteryPolicy.evaluate(
            currentChargePercent: battery.chargePercent,
            isCurrentlyInhibited: isChargingInhibited,
            isHardwareCharging: battery.isCharging,
            didRaiseLimit: didRaiseLimit
        )

        let result: (ok: Bool, message: String)
        switch action {
        case .inhibitCharging:
            let res = smcController.setChargingInhibited(true)
            if res.ok {
                isChargingInhibited = true
                if let led = batteryPolicy.desiredLEDMode(isChargingInhibited: true) {
                    smcController.setMagSafeLED(led)
                }
            }
            result = res

        case .allowCharging:
            let res = smcController.setChargingInhibited(false)
            if res.ok {
                isChargingInhibited = false
                if let led = batteryPolicy.desiredLEDMode(isChargingInhibited: false) {
                    smcController.setMagSafeLED(led)
                }
            }
            result = res

        case .keepCurrent:
            if forceApply && batteryPolicy.isEnabled {
                let res = smcController.setChargingInhibited(isChargingInhibited)
                if !res.ok {
                    sleepController.setPreventIdleSleepForCharging(false)
                    sleepController.cancelScheduledBatteryChargeWakeIfActive()
                    return res
                }
            }
            if let led = batteryPolicy.desiredLEDMode(isChargingInhibited: isChargingInhibited) {
                smcController.setMagSafeLED(led)
            }
            let msg = batteryPolicy.isEnabled
                ? "Charge limit active (\(batteryPolicy.limitPercent)%, resume \(batteryPolicy.resumePercent)%)"
                : "Charge limit off"
            result = (true, msg)
        }

        let preventIdle = result.ok && batteryPolicy.shouldPreventIdleSleep(
            battery: battery,
            clamshell: snapshot.clamshell,
            socPeakC: snapshot.thermals.socPeakC,
            isChargingInhibited: isChargingInhibited,
            isSystemSleepingOrDarkWake: isSystemSleepingOrDarkWake,
            limits: lidSafetyLimits
        )
        sleepController.setPreventIdleSleepForCharging(preventIdle)

        if result.ok,
           isSystemSleepingOrDarkWake,
           let wakeDelay = batteryPolicy.scheduledSleepWakeDelaySeconds(
               battery: battery,
               isChargingInhibited: isChargingInhibited
           )
        {
            _ = sleepController.scheduleBatteryChargeWake(afterSeconds: wakeDelay)
        } else {
            sleepController.cancelScheduledBatteryChargeWakeIfActive()
        }

        return result
    }

    private func writeBatteryMarker() {
        let dir = batteryMarkerURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? Data("1".utf8).write(to: batteryMarkerURL, options: .atomic)
    }

    private func removeBatteryMarker() {
        try? FileManager.default.removeItem(at: batteryMarkerURL)
    }
}
